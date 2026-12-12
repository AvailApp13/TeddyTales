// Грузит настоящий риг мишки (rive_native) — метка «rive», см. dart_test.yaml.
@Tags(['rive'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
import 'package:teddy_tales/widgets/bath_baby.dart';
import 'package:teddy_tales/widgets/bath_fx.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Малыш в ванной и смена подгузника (заказчик 01.12: по ТЗ у
/// новорождённого — сон, бутылочка, смена подгузника; «подгузник — сразу
/// следом за бутылочкой»). С 06.12 новорождённый сидит, как малыш стадии 2
/// (заказчик: мишка не лежит на полу нигде). `docs/baby-stage.md`,
/// «Ванная».
///
/// Нативный Rive в тестах не поднимается: голова малыша не загружается и
/// ничего не доигрывает — «доиграл» здесь говорит тест.
void main() {
  const phone = Size(393, 852);

  /// Экраны: два телефона, планшет 820 × 1180 (и он же после `TabletScale`,
  /// в 1,206 раза мельче — так его видит сцена).
  const screens = [
    (Size(375, 667), false),
    (Size(393, 852), false),
    (Size(820, 1180), true),
    (Size(680, 978.5), true),
  ];

  /// Верх ряда кнопок, верх лапы и низ шапки с кольцами — как их считает
  /// главный экран (без вырезов и панели навигации).
  double buttonsTop(Size s) => s.height - 34 - 44;
  double pawTop(Size s) => s.height - 24 - 70;
  const topReserve = 59.0 + 8 + 40 + 14 + 78;

  /// Лапа занимает столько от правого края сцены (круг 70 и отступ 16).
  const pawReach = 86.0;

  BathBabyPlace placeOn(Size size, bool tablet) => BathBabyPlace.of(
    RoomFrame.of(size, RoomKind.bath, tablet: tablet),
    topReserve: topReserve,
  );

  /// Рамка предмета с запасом на поворот: картинка 286 × 238, по диагонали
  /// — 0,65 ширины от середины.
  Rect itemBox(Offset p, double width) =>
      Rect.fromCenter(center: p, width: width * 1.24, height: width * 1.04);

  group('Место малыша в ванной', () {
    for (final (size, tablet) in screens) {
      test('рост — тот же, что в игровой и на кухне: $size', () {
        final bath = RoomFrame.of(size, RoomKind.bath, tablet: tablet);
        final nursery = RoomFrame.of(size, RoomKind.nursery, tablet: tablet);
        // 0,8 от «ребёнка» этой комнаты — и «ребёнок» в комнатах одного роста
        expect(
          NurseryBaby.unit(bath) * 1024,
          closeTo(BabyBody.headScale * bath.bearHeight, 1e-9),
        );
        expect(
          NurseryBaby.unit(bath),
          closeTo(NurseryBaby.unit(nursery), 1e-9),
        );
        expect(placeOn(size, tablet).unit, NurseryBaby.unit(bath));
      });

      test('сидит там же, где в игровой: на линии стоп «ребёнка», над '
          'кнопками и левее лапы, целиком в экране — $size', () {
        final frame = RoomFrame.of(size, RoomKind.bath, tablet: tablet);
        final place = placeOn(size, tablet);
        expect(place.origin, NurseryBaby.origin(frame));
        final u = place.unit;
        // ступни — на линии стоп «ребёнка», до кнопок — с запасом
        final childFeet =
            frame.bearTop + BabyBody.childFeet * frame.bearHeight / 1024;
        expect(place.floorY, closeTo(childFeet, 0.01));
        expect(place.floorY, lessThan(buttonsTop(size) - 12));
        // от лапки до лапки — в экране и левее лапы
        expect(place.origin.dx + 200 * u, greaterThanOrEqualTo(0));
        expect(
          place.origin.dx + 800 * u,
          lessThan(size.width - pawReach),
        );
        // голова ниже шапки с кольцами
        expect(place.body(const Offset(512, 20)).dy, greaterThan(topReserve));
      });
    }
  });

  group('Пути предметов', () {
    for (final (size, tablet) in screens) {
      test('старый — вправо-вверх за край, под мордочкой и выше лапы: '
          '$size', () {
        final place = placeOn(size, tablet);
        final path = place.oldPath;
        final half = place.oldWidth * 0.62;
        expect(path.from, place.hips);
        for (var i = 0; i <= 40; i++) {
          final p = BathBabyPlace.along(path, i / 40);
          // от бёдер — только вправо и вверх
          expect(p.dx, greaterThanOrEqualTo(place.hips.dx - 1e-6));
          expect(p.dy, lessThanOrEqualTo(place.hips.dy + 1e-6));
          // на мордочку не заходит ни краем (голова — прямо над бёдрами)
          expect(
            itemBox(p, place.oldWidth).overlaps(place.faceZone),
            isFalse,
            reason: 'на мордочке: $p',
          );
          // выше лапы и кнопок
          expect(p.dy + half, lessThan(pawTop(size)));
          // и не под шапку
          expect(p.dy - half, greaterThan(topReserve));
        }
        // уходит за правый край целиком
        expect(
          path.to.dx - place.oldWidth / 2,
          greaterThanOrEqualTo(size.width),
        );
      });

      test('свежий — из-под полки справа от мордочки в облако: $size', () {
        final place = placeOn(size, tablet);
        final path = place.freshPath;
        final half = place.freshWidth * 0.62;
        expect(path.to, place.hips);
        var last = path.from.dy;
        for (var i = 0; i <= 40; i++) {
          final p = BathBabyPlace.along(path, i / 40);
          // на мордочку не заходит ни краем — голова между полкой и бёдрами
          expect(
            itemBox(p, place.freshWidth).overlaps(place.faceZone),
            isFalse,
            reason: 'на мордочке: $p',
          );
          // в экране, под шапкой с кольцами
          expect(p.dx - half, greaterThanOrEqualTo(0));
          expect(p.dx + half, lessThanOrEqualTo(size.width + half));
          expect(p.dy - half * 0.84, greaterThanOrEqualTo(topReserve));
          // только вниз — слетает, а не взлетает
          expect(p.dy, greaterThanOrEqualTo(last - 1e-6));
          last = p.dy;
          // ложится на бёдра — выше кнопок
          expect(p.dy, lessThan(buttonsTop(size)));
        }
      });
    }

    test('высокий планшет: свежий под шапкой — и правее мордочки', () {
      // шапка с кольцами ниже полки: свежий появляется под ней, сбоку от
      // головы, а не над ушками
      const size = Size(680, 978.5);
      final place = BathBabyPlace.of(
        RoomFrame.of(size, RoomKind.bath, tablet: true),
        topReserve: 330,
      );
      final path = place.freshPath;
      expect(path.from.dy, greaterThan(330));
      for (var i = 0; i <= 40; i++) {
        final p = BathBabyPlace.along(path, i / 40);
        expect(
          itemBox(p, place.freshWidth).overlaps(place.faceZone),
          isFalse,
          reason: 'на мордочке: $p',
        );
      }
    });

    test('предмет проявляется и тает плавно, без скачков', () {
      final place = placeOn(phone, false);
      // быстрее всего — первые кадры старого (вылетает из пара, ещё не
      // виден) и середина пути свежего (слетает с полки через пол-экрана)
      for (final (pose, span, stride) in [
        (
          (double t) => BathBaby.oldPose(t, place.oldPath),
          BathBaby.offTime,
          22.0,
        ),
        (
          (double t) => BathBaby.freshPose(t, place.freshPath),
          BathBaby.onTime,
          22.0,
        ),
        (
          (double t) => BathBaby.stillPose(t, place.hips),
          BathBaby.creditAt,
          0.001,
        ),
      ]) {
        expect(pose(-0.01), isNull);
        expect(pose(span), isNull);
        expect(pose(0)!.opacity, 0);
        expect(pose(span - 1e-4)!.opacity, lessThan(0.01));
        expect(pose(span / 2)!.opacity, 1);
        var before = pose(0)!;
        for (var t = 1 / 60; t < span; t += 1 / 60) {
          final now = pose(t)!;
          // за кадр — не больше шестой части видимости и [stride] pt пути
          expect((now.opacity - before.opacity).abs(), lessThan(0.17));
          expect((now.at - before.at).distance, lessThan(stride));
          expect((now.scale - before.scale).abs(), lessThan(0.035));
          before = now;
        }
      }
    });

    test('свежий в ширину шортиков, старый — чуть меньше', () {
      // рамки картинок — с полями ореола по 15 px при предмете 256 px
      expect(BathBaby.freshWidth * 256 / 286, closeTo(185, 1));
      expect(BathBaby.oldWidth * 256 / 286, closeTo(165, 1));
      expect(BathBaby.oldWidth, lessThan(BathBaby.freshWidth));
    });
  });

  group('Пар и искорки', () {
    test('пар — на теле: плотная часть ниже подбородка, край ниже рта', () {
      final fx = BathFx();
      addTearDown(fx.dispose);
      final cloud = fx.cloud(
        BathBaby.steamCentre,
        w: BathBaby.steamRadii.width,
        h: BathBaby.steamRadii.height,
      );
      // рот сидящего — y 502, низ капюшона — y 558–562 (ед. артборда)
      const mouth = 502.0;
      const chin = 562.0;
      final size = BathBaby.steamRadii.longestSide;
      for (final lobe in cloud.lobes) {
        // клуб, поднятый к голове до предела
        final y = cloud.c.dy - lobe.reach * cloud.h;
        final r = size * lobe.size * 1.04;
        // плотная середина клуба (до 55 % радиуса) — ниже подбородка
        expect(y - r * 0.55, greaterThan(chin));
        // и самый край клуба, где пар уже прозрачен, — ниже рта
        expect(y - r, greaterThan(mouth));
      }
      // середина облака — тоже
      expect(cloud.c.dy - size * 0.78 * 0.55, greaterThan(chin));
      expect(cloud.c.dy - size * 0.78, greaterThan(mouth));
      // облако — у бёдер: смена идёт под паром
      expect((BathBaby.steamCentre - BathBaby.hips).distance, lessThan(100));
      // ножки (x 290…770) накрыты по ширине
      expect(cloud.c.dx - cloud.w, lessThan(290));
      expect(cloud.c.dx + cloud.w, greaterThan(770));
      // низ — у ступней, не дальше: до кнопок на маленьком телефоне 24 pt
      final reach = cloud.h * 0.8 + size * 0.56 * 1.04;
      expect(cloud.c.dy + reach, lessThan(BabyBody.sitFeet + 70));
    });

    test('мордочка — над телом, бёдра и пар — ниже', () {
      final face = BathBaby.faceZone;
      expect(face.bottom, greaterThanOrEqualTo(562));
      expect(face.bottom, lessThan(BathBaby.hips.dy - 150));
      expect(face.contains(const Offset(513, 502)), isTrue);
      expect(face.contains(BathBaby.hips), isFalse);
      expect(face.contains(BathBaby.steamCentre), isFalse);
    });
  });

  group('Смена подгузника', () {
    late BearFaceCue cue;
    late List<BearFace?> shown;
    late List<DiaperStep> steps;
    late int changed;
    late int done;
    late int aborted;
    late int idleDone;

    setUp(() {
      cue = BearFaceCue();
      shown = [];
      steps = [];
      changed = 0;
      done = 0;
      aborted = 0;
      idleDone = 0;
      cue.addListener(() => shown.add(cue.face));
    });
    tearDown(() => cue.dispose());

    /// Экран теста — ровно телефон: малыш считает место от ширины сцены.
    Future<void> useScreen(WidgetTester tester, [Size size = phone]) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    Widget bath({
      int diaper = 0,
      BabyLook look = BabyLook.newborn,
      bool still = false,
      BearSkin skin = BearSkin.boy,
      Size scene = phone,
    }) {
      final frame = RoomFrame.of(scene, RoomKind.bath);
      return MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(size: scene, disableAnimations: still),
          child: Stack(
            children: [
              Positioned.fill(
                child: BathBaby(
                  look: look,
                  skin: skin,
                  frame: frame,
                  cue: cue,
                  mood: BearMood.normal,
                  trait: BearTrait.active,
                  topReserve: topReserve,
                  diaper: diaper,
                  onDiaperChanged: () => changed++,
                  onDiaperDone: () => done++,
                  onDiaperAbort: () => aborted++,
                  onDone: () => idleDone++,
                  onStep: steps.add,
                ),
              ),
            ],
          ),
        ),
      );
    }

    RiveBearTrial head(WidgetTester tester) =>
        tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));

    /// Голова доиграла то, что играла.
    void headDone(WidgetTester tester) => head(tester).onDone!();

    BathFx fx(WidgetTester tester) =>
        tester.state<BathBabyState>(find.byType(BathBaby)).fx;

    bool babyIgnoresTouch(WidgetTester tester) => tester
        .widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byKey(BathBaby.babyKey),
                matching: find.byType(IgnorePointer),
              )
              .first,
        )
        .ignoring;

    Rect item(WidgetTester tester, Key key) => tester.getRect(find.byKey(key));

    Future<void> wait(WidgetTester tester, double seconds) async {
      final frames = (seconds * 60).round();
      for (var i = 0; i < frames; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
    }

    testWidgets('новорождённый сидит там же, где малыш, — один экземпляр', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      final place = placeOn(phone, false);
      expect(
        tester.widget<NurseryBaby>(find.byType(NurseryBaby)).look,
        BabyLook.newborn,
      );
      // голова — на месте сидящего, без поворота и сдвига
      expect(tester.getRect(find.byType(RiveBearTrial)).topLeft, place.origin);
      // голова — только голова, того же героя, что в игровой
      expect(head(tester).headOnly, isTrue);
      expect(head(tester).holdStill, isFalse);
      expect(babyIgnoresTouch(tester), isFalse);
      expect(steps, isEmpty);
      final baby = tester.state(find.byType(NurseryBaby));

      await tester.pumpWidget(bath(look: BabyLook.sitting));
      expect(
        tester.widget<NurseryBaby>(find.byType(NurseryBaby)).look,
        BabyLook.sitting,
      );
      expect(tester.getRect(find.byType(RiveBearTrial)).topLeft, place.origin);
      expect(tester.state(find.byType(NurseryBaby)), same(baby));
    });

    testWidgets('пар → старый улетел → свежий лёг → гигиена → улыбка', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      final place = placeOn(phone, false);
      await tester.pumpWidget(bath(diaper: 1));
      expect(steps, [DiaperStep.steamIn]);
      // голова своих движений не начинает, касаний малыш не ловит
      expect(head(tester).holdStill, isTrue);
      expect(babyIgnoresTouch(tester), isTrue);

      // пар нарастает над телом; предметов ещё нет
      await wait(tester, 0.2);
      final cloud = fx(tester).cloudNow!;
      expect(cloud.level, inExclusiveRange(0.3, 1.0));
      expect(cloud.c, place.steamCentre);
      expect(find.byKey(BathBaby.oldKey), findsNothing);
      expect(find.byKey(BathBaby.freshKey), findsNothing);

      // 0,4 с — старый выходит из пара у бёдер, вправо — под мордочкой
      await wait(tester, 0.3);
      expect(steps.last, DiaperStep.off);
      expect(cloud.level, 1);
      final out = item(tester, BathBaby.oldKey).center;
      expect(out.dx, greaterThan(place.hips.dx));
      expect(out.dx - place.hips.dx, lessThan(place.steamRadii.width));
      expect(out.dy, lessThan(place.hips.dy));
      expect(out.dy, greaterThan(place.faceZone.bottom));
      // и улетает вправо-вверх
      await wait(tester, 0.4);
      final flying = item(tester, BathBaby.oldKey).center;
      expect(flying.dx, greaterThan(place.hips.dx + 10));
      expect(flying.dy, lessThan(place.hips.dy - 60));
      expect(find.byKey(BathBaby.freshKey), findsNothing);

      // 1,1 с — свежий под полкой с полотенцами (через 0,1 с шага — ещё
      // у полки: сдвинулся меньше чем на полпредмета)
      await wait(tester, 0.3);
      expect(steps.last, DiaperStep.on);
      expect(find.byKey(BathBaby.oldKey), findsNothing);
      expect(
        (item(tester, BathBaby.freshKey).center - place.freshPath.from)
            .distance,
        lessThan(place.freshWidth / 2),
      );
      expect(changed, 0);

      // 1,9 с — лёг на место: гигиена, ровно один раз; искорки заряжены
      await wait(tester, 0.65);
      expect(changed, 0);
      await wait(tester, 0.1);
      expect(steps.last, DiaperStep.steamOut);
      expect(changed, 1);
      expect(fx(tester).sparksNow, hasLength(BathBaby.sparks));
      expect(shown, isEmpty);

      // 2,05 с — тихая «Улыбка»; пар расходится
      await wait(tester, 0.15);
      expect(shown, [BearFace.love]);
      expect(fx(tester).cloudNow!.level, lessThan(1));
      await wait(tester, 0.4);
      expect(steps.last, DiaperStep.glad);
      expect(fx(tester).cloudNow, isNull);
      expect(find.byKey(BathBaby.freshKey), findsNothing);

      // конец — когда малыш доулыбался, а не по часам
      await wait(tester, 1);
      expect(steps.last, DiaperStep.glad);
      expect(done, 0);
      expect(head(tester).holdStill, isTrue);
      headDone(tester);
      await wait(tester, 0.05);
      expect(steps.last, DiaperStep.idle);
      expect(done, 1);
      expect(head(tester).holdStill, isFalse);
      expect(babyIgnoresTouch(tester), isFalse);
      expect(steps, [
        DiaperStep.steamIn,
        DiaperStep.off,
        DiaperStep.on,
        DiaperStep.steamOut,
        DiaperStep.glad,
        DiaperStep.idle,
      ]);
      expect((changed, aborted, idleDone), (1, 0, 0));

      // искорки догорают — тикер встаёт; после смены «доиграл» идёт дальше
      await wait(tester, 3);
      expect(fx(tester).idle, isTrue);
      headDone(tester);
      expect(idleDone, 1);
      expect(shown, [BearFace.love]);
    });

    testWidgets('искорки — у тела: не на мордочке, не под кнопками', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      final place = placeOn(phone, false);
      await tester.pumpWidget(bath(diaper: 1));
      await wait(tester, BathBaby.creditAt + 0.05);
      final sparks = fx(tester).sparksNow;
      expect(sparks, hasLength(BathBaby.sparks));
      for (final s in sparks) {
        final box = Rect.fromCircle(center: s.p, radius: s.r);
        // ниже мордочки — она над телом
        expect(box.top, greaterThan(place.faceZone.bottom));
        expect(box.left, greaterThan(0));
        expect(box.right, lessThan(phone.width));
        expect(box.bottom, lessThanOrEqualTo(place.floorY));
        expect(box.top, greaterThan(topReserve));
        // вспыхивают одна за другой — после зачёта, в течение секунды
        expect(-s.age, inInclusiveRange(0.0, 1.3));
      }
    });

    testWidgets('покадрово: предметы не заходят на мордочку и под кнопки', (
      tester,
    ) async {
      for (final (size, tablet) in screens.where((s) => !s.$2)) {
        await useScreen(tester, size);
        await tester.pumpWidget(bath(scene: size));
        final place = placeOn(size, tablet);
        await tester.pumpWidget(bath(scene: size, diaper: 1));
        var seen = 0;
        for (var i = 0; i < (BathBaby.creditAt * 60).round() + 6; i++) {
          await tester.pump(const Duration(microseconds: 16667));
          for (final key in [BathBaby.oldKey, BathBaby.freshKey]) {
            if (find.byKey(key).evaluate().isEmpty) continue;
            seen++;
            final r = item(tester, key);
            expect(
              itemBox(r.center, r.width).overlaps(place.faceZone),
              isFalse,
              reason: '$size, кадр $i: ${r.center}',
            );
            expect(r.center.dy, lessThan(buttonsTop(size)));
          }
        }
        // старый и свежий видны почти всю смену
        expect(seen, greaterThan(60));
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        await tester.pump();
      }
    });

    testWidgets('малышка девочки: её голова и тело, та же смена подгузника', (
      tester,
    ) async {
      // заказчик 12.12: «Вариант №1» — места смены общие с мальчиком
      // (`faceZone`, пар, бёдра): тело девочки в той же рамке
      await tester.pumpWidget(bath(skin: BearSkin.girl));
      expect(head(tester).skin, BearSkin.girl);
      final images = [
        for (final image in tester.widgetList<Image>(find.byType(Image)))
          (image.image as AssetImage).assetName,
      ];
      expect(
        images,
        containsAll([BabyBody.sitGirlAsset, BabyBody.sitGirlShadowAsset]),
      );
      await useScreen(tester);
      await tester.pumpWidget(bath(skin: BearSkin.girl, diaper: 1));
      expect(steps, [DiaperStep.steamIn]);
      await wait(tester, 2.6);
      expect(steps.last, DiaperStep.glad);
      headDone(tester);
      await wait(tester, 0.05);
      expect(changed, 1);
      expect(done, 1);
    });

    testWidgets('пока меняют, новые нажатия не считаются', (tester) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(diaper: 1));
      await wait(tester, 1);
      await tester.pumpWidget(bath(diaper: 2));
      await wait(tester, 1.5);
      await tester.pumpWidget(bath(diaper: 3));
      await wait(tester, 6);
      expect(steps.where((s) => s == DiaperStep.steamIn), hasLength(1));
      expect((changed, done), (1, 1));

      // кончилось — следующее нажатие снова меняет
      await tester.pumpWidget(bath(diaper: 4));
      expect(steps.last, DiaperStep.steamIn);
    });

    testWidgets('улыбка так и не доиграла — смена всё равно кончается', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(diaper: 1));
      // «доиграл» до улыбки — это голова свернула своё движение, не в счёт
      await wait(tester, 0.5);
      headDone(tester);
      await wait(
        tester,
        BathBaby.creditAt + BathBaby.smileAt + BathBaby.gladLimit - 0.6,
      );
      expect(steps.last, DiaperStep.glad);
      expect(done, 0);
      await wait(tester, 0.2);
      expect(steps.last, DiaperStep.idle);
      expect((changed, done, idleDone), (1, 1, 0));
    });

    testWidgets('сцену сняли до зачёта — не засчитано; после — один раз', (
      tester,
    ) async {
      await useScreen(tester);
      // лежит на коврике — снимать нечего
      await tester.pumpWidget(bath());
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(aborted, 0);

      // старый ещё летит — сняли: смены не было
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(diaper: 1));
      await wait(tester, 1);
      await tester.pumpWidget(const SizedBox());
      expect(aborted, 1);
      await tester.pump();
      await tester.pump();
      expect((changed, done, aborted), (0, 0, 1));

      // свежий уже лёг — сняли: засчитано раньше, второй раз не считается
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(diaper: 1));
      await wait(tester, BathBaby.creditAt + 0.3);
      expect(changed, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect((changed, done, aborted), (1, 0, 2));

      // доулыбался — снятая сцена ни о чём не говорит
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(diaper: 1));
      await wait(tester, 7);
      expect((changed, done), (2, 1));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(aborted, 2);
    });

    testWidgets('«убрать анимацию»: без пара и полёта, смена та же', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath(still: true));
      final place = placeOn(phone, false);
      await tester.pumpWidget(bath(still: true, diaper: 1));
      var seen = 0;
      for (var i = 0; i < 60 * 7; i++) {
        await tester.pump(const Duration(microseconds: 16667));
        expect(fx(tester).cloudNow, isNull);
        expect(fx(tester).sparksNow, isEmpty);
        expect(find.byKey(BathBaby.oldKey), findsNothing);
        if (find.byKey(BathBaby.freshKey).evaluate().isNotEmpty) {
          seen++;
          // свежий — на бёдрах, никуда не летит
          expect(
            (item(tester, BathBaby.freshKey).center - place.hips).distance,
            lessThan(0.01),
          );
        }
      }
      expect(seen, greaterThan(60));
      expect(shown, [BearFace.love]);
      expect(steps.last, DiaperStep.idle);
      expect((changed, done, aborted), (1, 1, 0));
    });

    testWidgets('сидящему малышу подгузник не меняют', (tester) async {
      await useScreen(tester);
      await tester.pumpWidget(bath(look: BabyLook.sitting));
      await tester.pumpWidget(bath(look: BabyLook.sitting, diaper: 1));
      await wait(tester, 3);
      expect(steps, isEmpty);
      expect((changed, done), (0, 0));
    });
  });

  group('Учёт смены на главном экране', () {
    test('«Подгузник» занята до конца улыбки; засчитано один раз', () {
      final ticket = DiaperTicket();
      expect(ticket.start(), isTrue);
      expect((ticket.run, ticket.busy, ticket.changes), (1, true, 0));
      // второе нажатие, пока меняют, — не считается
      expect(ticket.start(), isFalse);
      expect(ticket.run, 1);
      // свежий лёг — засчитать; второй раз за ту же смену — нет
      expect(ticket.credit(), isTrue);
      expect(ticket.credit(), isFalse);
      expect((ticket.busy, ticket.changes), (true, 1));
      ticket.end();
      expect(ticket.busy, isFalse);
      // кончилось — больше не засчитывается и не обрывается
      expect(ticket.credit(), isFalse);
      expect(ticket.cancel(), isFalse);
      expect(ticket.start(), isTrue);
      expect(ticket.run, 2);
    });

    test('оборвали до зачёта — смены нет; после — она уже засчитана', () {
      final early = DiaperTicket()..start();
      expect(early.cancel(), isTrue);
      expect(early.cancel(), isFalse);
      expect(early.credit(), isFalse);
      expect((early.busy, early.changes), (false, 0));

      final late = DiaperTicket()..start();
      expect(late.credit(), isTrue);
      expect(late.cancel(), isTrue);
      expect(late.credit(), isFalse);
      expect((late.busy, late.changes), (false, 1));
    });
  });

  group('Кнопки ванной', () {
    test(
      'у «ребёнка» подгузник не меняют; у девочки — малышка, как у мальчика',
      () {
        // девочка: с 12.12 её малышка («Вариант №1») — новорождённая на
        // стадии 1, «Подгузник» меняют так же
        expect(
          babyLook(
            hero: BearSkin.girl,
            server: BearStage.newborn,
            picked: BearStage.newborn,
          ),
          BabyLook.newborn,
        );
        expect(
          babyLook(hero: BearSkin.girl, server: BearStage.firstSteps),
          BabyLook.child,
        );
        // мальчик без плитки: с 05.12 малыш по стадии сервера включён —
        // на стадии 1 новорождённый (сидит), «Подгузник» меняют; «ребёнок» —
        // со стадии 3
        expect(
          babyLook(hero: BearSkin.boy, server: BearStage.newborn),
          BabyLook.newborn,
        );
        expect(
          babyLook(hero: BearSkin.boy, server: BearStage.firstSteps),
          BabyLook.child,
        );
        expect(kDiaperHintToast, contains('Новорождённый'));
      },
    );

    test('плитка «Новорождённый» — новорождённый и кнопка «Подгузник»', () {
      expect(
        babyLook(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BabyLook.newborn,
      );
      expect(
        buttonStage(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BearStage.newborn,
      );
    });
  });
}
