import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/screens/home_screen.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
import 'package:teddy_tales/widgets/growth_scene.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Взрослый мишка («ребёнок») мельче общего роста только в игровой и стоя
/// в ванной: по стадиям ×0,80 / 0,88 / 0,95 — мальчик с 08.12 (макет «Б»),
/// девочка так же с 12.12 (до того ×0,85 на всех стадиях, макет «−15 %»
/// 07.12). Кухня, спальня и малыш стадий 1–2 — прежнего размера. Стопы — на
/// прежней линии пола. Сцена роста меняет рост плавно.
///
/// Без рига: только геометрия. Место мишка в ванной на настоящей сцене —
/// `bath_scene_test.dart`.
void main() {
  // экраны проверки: 375×667, 430×932, 360×800 и планшет 820×1180
  const phones = [Size(375, 667), Size(430, 932), Size(360, 800)];
  const tablet = Size(820, 1180);

  List<(String, RoomFrame)> framesOf(RoomKind room) => [
    for (final s in phones) ('$s', RoomFrame.of(s, room)),
    ('$tablet планшет', RoomFrame.of(tablet, room, tablet: true)),
  ];

  double feetOf(RoomFrame f) => f.bearTop + grownBearFeet * f.bearHeight;

  // Ванная на длинном экране (п. 33, 16.12): «ребёнок» — ростом как в
  // игровой (от высоты экрана), полный рост стоит на своей линии кадра.
  bool likeNursery(RoomFrame f) => f.fitted && f.camera.fittedStandLine != null;
  double baseOf(RoomFrame f) =>
      likeNursery(f) ? f.scene.height * bearScreenHeight : f.bearHeight;
  double topOf(RoomFrame f) => likeNursery(f)
      ? f.rect.top + f.camera.fittedStandLine! * f.rect.height - baseOf(f)
      : f.bearTop;

  test('таблица: 0,80 / 0,88 / 0,95 у обоих героев; стопы — 978 из 1024 '
      'артборда', () {
    expect(kFirstStepsGrownBearScale, 0.80);
    expect(kGrownBearScale, {
      BearStage.firstSteps: 0.80,
      BearStage.growing: 0.88,
      BearStage.adult: 0.95,
    });
    expect(grownBearFeet * 1024, BabyBody.childFeet);
    // общий рост не тронут — от него берут кухня, спальня и малыш
    expect(bearScreenHeight, 0.50);
  });

  test('доля по стадии: мальчик и девочка растут одинаково (12.12)', () {
    for (final hero in BearSkin.values) {
      expect(grownBearScale(hero: hero, stage: BearStage.firstSteps), 0.8);
      expect(grownBearScale(hero: hero, stage: BearStage.growing), 0.88);
      expect(grownBearScale(hero: hero, stage: BearStage.adult), 0.95);
      // «ребёнок» стадий 1–2 (девочка, пока нет её малыша; мальчик — без
      // малыша по стадии) — как «Первые шаги»
      for (final s in [BearStage.newborn, BearStage.crawling]) {
        expect(grownBearScale(hero: hero, stage: s), 0.8);
      }
    }
  });

  const scales = [0.80, 0.85, 0.88, 0.95];

  for (final room in [RoomKind.nursery, RoomKind.bath]) {
    for (final (name, f) in framesOf(room)) {
      test('${room.name}, $name: рост «ребёнка» по доле, вокруг стоп', () {
        final base = baseOf(f), top0 = topOf(f);
        for (final k in scales) {
          expect(f.grownBearHeight(k), closeTo(base * k, 1e-9));
          final box = f.grownBearBox(k);
          expect(box.height, closeTo(f.grownBearHeight(k), 1e-9));
          expect(box.width, closeTo(1.2 * box.height, 1e-9));
          expect(box.center.dx, closeTo(f.bearCenterX, 1e-9));
          expect(box.top, closeTo(f.grownBearTop(k), 1e-9));
          // подошвы на той же линии, что при полном росте: не поднялись
          expect(
            box.top + grownBearFeet * box.height,
            closeTo(top0 + grownBearFeet * base, 1e-9),
          );
          // макушка ниже полного роста на (1 − k) роста до стоп
          expect(box.top - top0, closeTo((1 - k) * grownBearFeet * base, 1e-9));
        }
        if (!likeNursery(f)) expect(top0 + grownBearFeet * base, feetOf(f));
        // мишка выше от стадии к стадии
        expect(f.grownBearBox(0.88).top, lessThan(f.grownBearBox(0.80).top));
        expect(f.grownBearBox(0.95).top, lessThan(f.grownBearBox(0.88).top));
      });
    }
  }

  for (final room in [RoomKind.kitchen, RoomKind.bedroom]) {
    for (final (name, f) in framesOf(room)) {
      test('${room.name}, $name: рост и полосы мишка — прежние', () {
        // кухня и спальня берут [RoomFrame.bearHeight] / свои доли кадра —
        // взрослый коэффициент их не касается
        // спальня на длинном экране — от высоты кадра (п. 28, 16.12)
        final screen = name.contains('планшет')
            ? f.bearHeight / bearScreenHeight
            : f.fitted
            ? f.rect.height
            : f.scene.height;
        expect(f.bearHeight, closeTo(screen * bearScreenHeight, 1e-9));
        expect(f.bearTop, closeTo(f.standY - f.bearHeight, 1e-9));
        for (final slice in f.bearSlices) {
          expect(slice.top, greaterThanOrEqualTo(f.bearTop - 1e-9));
        }
      });
    }
  }

  group('Игровая: облачко и сцена роста', () {
    for (final (name, f) in framesOf(RoomKind.nursery)) {
      test('$name: облачко «ребёнка» — у головы своего роста', () {
        for (final k in scales) {
          final spot = speechBubbleSpot(f, BabyLook.child, grownScale: k);
          final h = f.grownBearHeight(k);
          final top = f.grownBearTop(k);
          expect(spot.top, closeTo(top + 0.035 * h, 1e-9));
          expect(spot.right, closeTo(f.bearCenterX - 0.14 * h, 1e-9));
          // хвостик — к левому боку капюшона на уровне ушей
          expect(spot.tail.dx, closeTo(f.bearCenterX - 0.195 * h, 1e-9));
          expect(spot.tail.dy, closeTo(top + 0.24 * h, 1e-9));
          // облачко ниже прежнего ровно на столько же, на сколько
          // опустилась макушка, и не заходит на мишка
          final old = f.bearTop + 0.035 * f.bearHeight;
          expect(spot.top, greaterThan(old));
          expect(spot.right, lessThan(f.bearCenterX - 0.11 * h));
        }
      });

      test('$name: облачко малыша — на прежнем месте', () {
        for (final look in [BabyLook.newborn, BabyLook.sitting]) {
          final spot = speechBubbleSpot(f, look, grownScale: 0.95);
          expect(spot.top, f.bearTop + 0.035 * f.bearHeight);
          expect(spot.right, f.bearCenterX - 0.14 * f.bearHeight);
          expect(spot.tail, NurseryBaby.tailPoint(f));
        }
      });

      test('$name: коробка роста «ребёнка» — свой рост, низ на стопах', () {
        for (final k in scales) {
          final box = growthBoxOf(f, BabyLook.child, grownScale: k);
          final h = f.grownBearHeight(k);
          expect(box.bottom, closeTo(feetOf(f), 1e-9));
          expect(box.top, closeTo(f.grownBearTop(k) + 0.02 * h, 1e-9));
          expect(box.width, closeTo(0.551 * h, 1e-9));
        }
        // малыш — прежняя коробка по его телу и голове
        final baby = growthBoxOf(f, BabyLook.sitting, grownScale: 0.95);
        expect(
          baby.bottom,
          closeTo(
            NurseryBaby.toScene(f, Offset(0, BabyBody.sitBox.bottom)).dy,
            1e-6,
          ),
        );
      });
    }
  });

  group('Сцена роста: 3 → 4 и 4 → 5 — рост плавно, вокруг стоп', () {
    // Как в игровой (`_RoomScene._build`): коробка стоит по стадии на
    // экране ([GrowthDirector.lookStage]: до вспышки — «откуда», после —
    // «куда»), слой [GrowthBearMotion] дотягивается до промежуточного роста.
    Widget scene(GrowthDirector d, RoomFrame f, BearSkin hero) =>
        ValueListenableBuilder<int>(
          valueListenable: d.revision,
          builder: (context, _, _) {
            final step = d.step!;
            final k = grownBearScale(hero: hero, stage: d.lookStage ?? step.to);
            return Stack(
              children: [
                Positioned.fill(
                  child: GrowthBearMotion(
                    director: d,
                    pivot: growthBoxOf(
                      f,
                      BabyLook.child,
                      grownScale: k,
                    ).bottomCenter,
                    height: f.grownBearHeight(k),
                    resize: d.visible
                        ? (
                            from: grownBearScale(hero: hero, stage: step.from),
                            to: grownBearScale(hero: hero, stage: step.to),
                            box: k,
                          )
                        : null,
                    child: Stack(
                      children: [
                        Positioned.fromRect(
                          rect: f.grownBearBox(k),
                          child: const SizedBox(key: ValueKey('bear')),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );

    // мальчик (08.12) и девочка (12.12) — одинаково
    for (final (hero, skip, from, to) in [
      for (final h in BearSkin.values) ...[
        (h, 2, 0.80, 0.88),
        (h, 3, 0.88, 0.95),
      ],
    ]) {
      testWidgets('${hero.name} ${skip + 1} → ${skip + 2}: '
          '×$from → ×$to без скачка', (tester) async {
        const size = Size(430, 932);
        await tester.binding.setSurfaceSize(size);
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final f = RoomFrame.of(size, RoomKind.nursery);
        final d = GrowthDirector(vsync: tester);
        addTearDown(d.dispose);
        // без подскоков: здесь — рост вокруг стоп (у мальчика их и нет,
        // `_growthHops` в игровой; девочка с подскоками — проверка ниже)
        d.hops = (_) => false;
        // плитка «Подрос» по кругу: 1→2, 2→3, 3→4, 4→5
        for (var i = 0; i < skip; i++) {
          d.playTest();
          d.abort();
        }
        expect(d.playTest(), isTrue);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: scene(d, f, hero),
          ),
        );
        final feet = feetOf(f);
        double? prev;
        var maxJump = 0.0;
        Rect? start;
        // 60 к/с, вся сцена (3 с) и карточка
        for (var i = 0; i < 200; i++) {
          final r = tester.getRect(find.byKey(const ValueKey('bear')));
          start ??= r;
          // стопы — на прежней линии (масштаб вокруг них)
          expect(r.top + grownBearFeet * r.height, closeTo(feet, 0.5));
          if (prev != null) {
            maxJump = (r.height - prev).abs() > maxJump
                ? (r.height - prev).abs()
                : maxJump;
          }
          prev = r.height;
          await tester.pump(const Duration(microseconds: 16667));
        }
        // начало — рост «откуда», конец — «куда»
        expect(start!.height, closeTo(f.bearHeight * from, 0.5));
        expect(prev, closeTo(f.bearHeight * to, 0.5));
        // за кадр — не больше 1,5 % роста (прежняя вспышка меняла сразу
        // 8–9 %)
        expect(maxJump, lessThan(0.015 * f.bearHeight));
        d.abort();
      });
    }

    testWidgets('мальчик 2 → 3: малыш становится «ребёнком» ×0,80', (
      tester,
    ) async {
      final d = GrowthDirector(vsync: tester);
      addTearDown(d.dispose);
      d.hops = (_) => false;
      // 1 → 2 пропускаем, дальше по кругу — 2 → 3
      d.playTest();
      d.abort();
      expect(d.playTest(), isTrue);
      expect(d.step!.from, BearStage.crawling);
      expect(d.step!.to, BearStage.firstSteps);
      // до вспышки — малыш (рост малыша, без смены роста «ребёнка»)
      expect(d.lookStage, BearStage.crawling);
      expect(babyLook(hero: BearSkin.boy, server: d.lookStage!).isBaby, isTrue);
      for (var i = 0; i < 60 * 3; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      // после вспышки — «Первые шаги», «ребёнок» ростом ×0,80; доли
      // «откуда» и «куда» одинаковы — слой роста не дотягивает ничего
      expect(d.lookStage, BearStage.firstSteps);
      expect(
        babyLook(hero: BearSkin.boy, server: d.lookStage!).isBaby,
        isFalse,
      );
      expect(grownBearScale(hero: BearSkin.boy, stage: d.lookStage!), 0.80);
      expect(grownBearScale(hero: BearSkin.boy, stage: d.step!.from), 0.80);
      d.abort();
    });

    testWidgets('девочка 3 → 4 с подскоками: после сцены — ×0,88', (
      tester,
    ) async {
      const size = Size(430, 932);
      await tester.binding.setSurfaceSize(size);
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final f = RoomFrame.of(size, RoomKind.nursery);
      final d = GrowthDirector(vsync: tester);
      addTearDown(d.dispose);
      for (var i = 0; i < 2; i++) {
        d.playTest();
        d.abort();
      }
      d.playTest();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: scene(d, f, BearSkin.girl),
        ),
      );
      // после «пружинки» (2,6 с) и подскоков (к 2,9 с уже кончились) — рост
      // «Подрастающей»
      for (var i = 0; i < 60 * 2.95; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      final r = tester.getRect(find.byKey(const ValueKey('bear')));
      expect(r.height, closeTo(f.bearHeight * 0.88, 0.5));
      // стопы — на прежней линии, когда подскоки улеглись совсем (на 2,95 с
      // остаётся ≈1,5 px последнего приземления)
      for (var i = 0; i < 60 * 0.6; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      final s = tester.getRect(find.byKey(const ValueKey('bear')));
      expect(s.height, closeTo(f.bearHeight * 0.88, 0.5));
      expect(s.top + grownBearFeet * s.height, closeTo(feetOf(f), 0.5));
      d.abort();
    });

    testWidgets('доля пути: 0 до заливки, 1 после света и на карточке', (
      tester,
    ) async {
      final d = GrowthDirector(vsync: tester);
      addTearDown(d.dispose);
      expect(d.sizeProgress, 1);
      d.playTest();
      Future<void> run(double seconds) async {
        for (var i = 0; i < 60 * seconds; i++) {
          await tester.pump(const Duration(microseconds: 16667));
        }
      }

      await run(1.3);
      expect(d.sizeProgress, 0);
      await run(0.4);
      // посередине — на вспышке
      expect(d.sizeProgress, inExclusiveRange(0.1, 0.9));
      await run(0.6);
      expect(d.sizeProgress, 1);
      d.skip();
      expect(d.sizeProgress, 1);
      d.abort();
    });
  });
}
