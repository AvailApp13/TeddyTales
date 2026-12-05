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
/// следом за бутылочкой»). `docs/baby-stage.md`, «Ванная».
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

  BathBabyPlace placeOn(Size size, bool tablet, BabyLook look) =>
      BathBabyPlace.of(
        RoomFrame.of(size, RoomKind.bath, tablet: tablet),
        look,
        buttonsTop: buttonsTop(size),
        pawTop: pawTop(size),
        topReserve: topReserve,
      );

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
        for (final look in const [BabyLook.lying, BabyLook.sitting]) {
          expect(placeOn(size, tablet, look).unit, NurseryBaby.unit(bath));
        }
      });

      test('лежащий: тень над кнопками, ножки над лапой, весь в экране: '
          '$size', () {
        final frame = RoomFrame.of(size, RoomKind.bath, tablet: tablet);
        final place = placeOn(size, tablet, BabyLook.lying);
        final u = place.unit;
        // низ тени — не ближе 12 pt к ряду кнопок
        expect(
          place.shadowBottom,
          lessThanOrEqualTo(buttonsTop(size) - BathBaby.buttonsGap + 1e-6),
        );
        // ножки достают до лапы по ширине — тогда они над ней
        final right = place.origin.dx + BabyBody.lieRight * u;
        if (right > size.width - BathBaby.pawReach) {
          expect(
            place.legsBottom,
            lessThanOrEqualTo(pawTop(size) - BathBaby.pawGap + 1e-6),
          );
        }
        // от макушки до ножек — в ширине экрана
        expect(place.origin.dx + BabyBody.lieLeft * u, greaterThanOrEqualTo(0));
        expect(right, lessThanOrEqualTo(size.width));
        // не дальше мордочки коврика и не ближе к нам, чем край коврика
        final line = (place.sideY - frame.rect.top) / frame.rect.height * 1672;
        expect(line, lessThanOrEqualTo(BathBaby.lieLine + 1e-6));
        expect(line, greaterThan(1279), reason: 'дальний край коврика');
        // и не выше линии игровой: в ванной он ближе к нам
        expect(place.shift.dx, 0);
        expect(place.shift.dy, greaterThanOrEqualTo(0));
        // голова ниже шапки с кольцами
        expect(place.body(const Offset(512, 150)).dy, greaterThan(topReserve));
      });

      test('сидящий — там же, где в игровой: на линии стоп «ребёнка»: '
          '$size', () {
        final frame = RoomFrame.of(size, RoomKind.bath, tablet: tablet);
        final place = placeOn(size, tablet, BabyLook.sitting);
        expect(place.shift, Offset.zero);
        expect(
          place.origin,
          NurseryBaby.origin(frame, BabyLook.sitting, size.width),
        );
        final feet = place.origin.dy + BabyBody.sitFeet * place.unit;
        expect(feet, lessThan(buttonsTop(size)));
      });
    }

    test('телефон 393 × 852: на мордочке коврика, до кнопок — с запасом', () {
      final place = placeOn(phone, false, BabyLook.lying);
      final frame = RoomFrame.of(phone, RoomKind.bath);
      expect(
        (place.sideY - frame.rect.top) / frame.rect.height * 1672,
        closeTo(BathBaby.lieLine, 0.01),
      );
      expect(place.shift.dy, closeTo(37.5, 1));
      expect(buttonsTop(phone) - place.shadowBottom, greaterThan(12));
    });
  });

  group('Пути предметов', () {
    for (final (size, tablet) in screens) {
      test('старый — вправо-вверх за край, мимо мордочки и выше лапы: '
          '$size', () {
        final place = placeOn(size, tablet, BabyLook.lying);
        final path = place.oldPath;
        final half = place.oldWidth * 0.62;
        expect(path.from, place.hips);
        for (var i = 0; i <= 40; i++) {
          final p = BathBabyPlace.along(path, i / 40);
          // от бёдер — только вправо и вверх
          expect(p.dx, greaterThanOrEqualTo(place.hips.dx - 1e-6));
          expect(p.dy, lessThanOrEqualTo(place.hips.dy + 1e-6));
          // мордочка остаётся слева
          expect(p.dx - half, greaterThan(place.faceZone.right));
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

      test('свежий — из-под полки над ванной в облако, мимо мордочки: '
          '$size', () {
        final place = placeOn(size, tablet, BabyLook.lying);
        final path = place.freshPath;
        final half = place.freshWidth * 0.62;
        final face = place.faceZone.inflate(half * 0.5);
        expect(path.to, place.hips);
        var last = path.from.dy;
        for (var i = 0; i <= 40; i++) {
          final p = BathBabyPlace.along(path, i / 40);
          expect(face.contains(p), isFalse, reason: 'на мордочке: $p');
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

    test('предмет проявляется и тает плавно, без скачков', () {
      final place = placeOn(phone, false, BabyLook.lying);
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
    test('пар — над телом: плотная часть не доходит до подбородка', () {
      final fx = BathFx();
      addTearDown(fx.dispose);
      final cloud = fx.cloud(
        BathBaby.steamCentre,
        w: BathBaby.steamRadii.width,
        h: BathBaby.steamRadii.height,
      );
      // рот лежащего — x 601, подбородок — x ≈ 660 (ед. артборда головы)
      const mouth = 601.0;
      const chin = 660.0;
      final size = BathBaby.steamRadii.longestSide;
      for (final lobe in cloud.lobes) {
        final x = cloud.c.dx + lobe.reach * cloud.w * -1;
        final r = size * lobe.size * 1.04;
        // плотная середина клуба (до 55 % радиуса) — правее подбородка
        expect(x - r * 0.55, greaterThan(chin));
        // и самый край клуба, где пар уже прозрачен, — правее рта
        expect(x - r, greaterThan(mouth));
      }
      // середина облака — на бёдрах: смена идёт под паром
      expect((BathBaby.steamCentre - BathBaby.hips).distance, lessThan(60));
      // ножки (до x 1109) накрыты
      expect(cloud.c.dx + cloud.w, greaterThan(BabyBody.lieRight));
    });

    test('мордочка — левее шеи, бёдра и пар — правее', () {
      expect(BathBaby.faceZone.right, greaterThan(660));
      expect(BathBaby.faceZone.right, lessThan(BathBaby.hips.dx - 150));
      expect(BathBaby.faceZone.contains(const Offset(601, 419)), isTrue);
      expect(BathBaby.faceZone.contains(BathBaby.hips), isFalse);
      expect(BathBaby.faceZone.contains(BathBaby.steamCentre), isFalse);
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
      BabyLook look = BabyLook.lying,
      bool still = false,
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
                  frame: frame,
                  cue: cue,
                  mood: BearMood.normal,
                  trait: BearTrait.active,
                  buttonsTop: buttonsTop(scene),
                  pawTop: pawTop(scene),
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

    testWidgets('новорождённый лежит на мордочке коврика, малыш сидит', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      final place = placeOn(phone, false, BabyLook.lying);
      expect(
        tester.widget<NurseryBaby>(find.byType(NurseryBaby)).look,
        BabyLook.lying,
      );
      final shift = tester
          .widget<Transform>(find.byKey(BathBaby.babyKey))
          .transform
          .getTranslation();
      expect(Offset(shift.x, shift.y), place.shift);
      // голова — только голова, того же героя, что в игровой
      expect(head(tester).headOnly, isTrue);
      expect(head(tester).holdStill, isFalse);
      expect(babyIgnoresTouch(tester), isFalse);
      expect(steps, isEmpty);

      await tester.pumpWidget(bath(look: BabyLook.sitting));
      expect(
        tester.widget<NurseryBaby>(find.byType(NurseryBaby)).look,
        BabyLook.sitting,
      );
      final sit = tester
          .widget<Transform>(find.byKey(BathBaby.babyKey))
          .transform
          .getTranslation();
      expect(Offset(sit.x, sit.y), Offset.zero);
    });

    testWidgets('пар → старый улетел → свежий лёг → гигиена → улыбка', (
      tester,
    ) async {
      await useScreen(tester);
      await tester.pumpWidget(bath());
      final place = placeOn(phone, false, BabyLook.lying);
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

      // 0,4 с — старый выходит из пара над бёдрами
      await wait(tester, 0.3);
      expect(steps.last, DiaperStep.off);
      expect(cloud.level, 1);
      final out = item(tester, BathBaby.oldKey).center;
      expect((out.dx - place.hips.dx).abs(), lessThan(20));
      expect(out.dy, lessThan(place.hips.dy));
      expect(out.dy, greaterThan(place.hips.dy - 2 * place.steamRadii.height));
      // и улетает вправо-вверх
      await wait(tester, 0.4);
      final flying = item(tester, BathBaby.oldKey).center;
      expect(flying.dx, greaterThan(place.hips.dx + 10));
      expect(flying.dy, lessThan(place.hips.dy - 60));
      expect(find.byKey(BathBaby.freshKey), findsNothing);

      // 1,1 с — свежий под полкой с полотенцами
      await wait(tester, 0.3);
      expect(steps.last, DiaperStep.on);
      expect(find.byKey(BathBaby.oldKey), findsNothing);
      expect(
        (item(tester, BathBaby.freshKey).center - place.freshPath.from)
            .distance,
        lessThan(12),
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
      final place = placeOn(phone, false, BabyLook.lying);
      await tester.pumpWidget(bath(diaper: 1));
      await wait(tester, BathBaby.creditAt + 0.05);
      final sparks = fx(tester).sparksNow;
      expect(sparks, hasLength(BathBaby.sparks));
      for (final s in sparks) {
        final box = Rect.fromCircle(center: s.p, radius: s.r);
        expect(box.left, greaterThan(place.faceZone.right));
        expect(box.right, lessThan(phone.width));
        expect(box.bottom, lessThanOrEqualTo(place.sideY));
        expect(box.top, greaterThan(topReserve));
        // вспыхивают одна за другой — после зачёта, в течение секунды
        expect(-s.age, inInclusiveRange(0.0, 1.3));
      }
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
      final place = placeOn(phone, false, BabyLook.lying);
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
    test('у девочки и у «ребёнка» подгузник не меняют — вид не малыш', () {
      // девочка: вид всегда «ребёнок», кнопки — по стадии сервера
      expect(
        babyLook(
          hero: BearSkin.girl,
          server: BearStage.newborn,
          picked: BearStage.newborn,
        ),
        BabyLook.child,
      );
      // мальчик без плитки: с 05.12 малыш по стадии сервера включён —
      // на стадии 1 лежит, «Подгузник» меняют; «ребёнок» — со стадии 3
      expect(
        babyLook(hero: BearSkin.boy, server: BearStage.newborn),
        BabyLook.lying,
      );
      expect(
        babyLook(hero: BearSkin.boy, server: BearStage.firstSteps),
        BabyLook.child,
      );
      expect(kDiaperHintToast, contains('Новорождённый'));
      expect(kBabyWashSoonToast, contains('Ребёнок'));
    });

    test('плитка «Новорождённый» — малыш лежит и кнопка «Подгузник»', () {
      expect(
        babyLook(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BabyLook.lying,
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
