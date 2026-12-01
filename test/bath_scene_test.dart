import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Купание в ванной (заказчик 01.12): коврик → пар → ванна (трёт капюшон и
/// хихикает, встряхивает головой, улыбается) → пар → коврик (отряхивается
/// «как собачка») → гигиена.
///
/// Нативный Rive в тестах не поднимается: файл мишка не загружается и сам
/// мишка ничего не доигрывает — «доиграл» здесь говорит тест, как в
/// `kitchen_bear_chain_test.dart`.
void main() {
  const scene = Size(393, 852);
  late BearFaceCue cue;
  late List<BearFace?> shown;
  late List<BathStep> steps;
  late int soaked;
  late int washed;
  late int aborted;

  setUp(() {
    cue = BearFaceCue();
    shown = [];
    steps = [];
    soaked = 0;
    washed = 0;
    aborted = 0;
    cue.addListener(() => shown.add(cue.face));
  });
  tearDown(() => cue.dispose());

  Widget bath({int run = 0, BearSkin skin = BearSkin.boy, bool still = false}) {
    final frame = RoomFrame.of(scene, RoomKind.bath);
    return MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: scene, disableAnimations: still),
        child: SizedBox.fromSize(
          size: scene,
          child: Stack(
            children: [
              Positioned.fill(
                child: BathScene(
                  frame: frame,
                  cue: cue,
                  skin: skin,
                  run: run,
                  onSoaked: () => soaked++,
                  onWashed: () => washed++,
                  onAbort: () => aborted++,
                  onStep: steps.add,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  RiveBearTrial bear(WidgetTester tester) =>
      tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));

  /// Мишка доиграл то, что играл.
  void bearDone(WidgetTester tester) => bear(tester).onDone!();

  double opacity(WidgetTester tester) => tester
      .widget<Opacity>(
        find.ancestor(
          of: find.byType(RiveBearTrial),
          matching: find.byType(Opacity),
        ),
      )
      .opacity;

  /// Наклон-сдвиг коробки мишка сейчас и опора качания.
  Transform swayLayer(WidgetTester tester) =>
      tester.widget<Transform>(find.byKey(BathScene.swayKey));
  double sway(WidgetTester tester) => swayLayer(tester).transform.entry(0, 1);

  Finder tubFront() => find.byWidgetPredicate(
    (w) =>
        w is Image &&
        w.image is AssetImage &&
        (w.image as AssetImage).assetName == BathScene.tubFrontAsset,
  );

  Future<void> wait(WidgetTester tester, double seconds) async {
    final frames = (seconds * 60).round();
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
  }

  testWidgets('мальчик: шаги по порядку, лапки, мимика, отряхивание', (
    tester,
  ) async {
    await tester.pumpWidget(bath());
    // стоит на коврике: в рост, передней пены нет, касания ловит
    expect(bear(tester).seated, isFalse);
    expect(tubFront(), findsNothing);
    expect(steps, isEmpty);

    await tester.pumpWidget(bath(run: 1));
    expect(steps, [BathStep.vanish]);

    // тает в облачке пара
    await wait(tester, 0.3);
    expect(opacity(tester), lessThan(0.1));
    expect(soaked, 0);

    // под паром — в ванне: сидит, руки целые, лапки на бортике (30°)
    await wait(tester, 0.1);
    expect(steps.last, BathStep.tubIn);
    expect(soaked, 1);
    expect(bear(tester).seated, isTrue);
    expect(bear(tester).tuckArms, isFalse);
    expect(tubFront(), findsOneWidget);
    expect(
      bear(tester).arms,
      const BearArmPose('paw_up_both', at: BathScene.armsRest, serial: 1),
    );

    // проявляется и начинает тереть капюшон, хихикая
    await wait(tester, 0.45);
    expect(steps.last, BathStep.giggle);
    expect(opacity(tester), 1);
    expect(cue.face, BearFace.laugh);
    final rub = bear(tester).arms!;
    expect(rub.clip, 'paw_up_both');
    expect(rub.at, BathScene.armsRest);
    expect(rub.to, BathScene.rubTo);

    // шаг — когда мишка доиграл, а не по часам
    await wait(tester, 2);
    expect(steps.last, BathStep.giggle);
    bearDone(tester);
    await wait(tester, 0.05);
    expect(steps.last, BathStep.shake);
    expect(cue.face, BearFace.bonusShake);

    // пока трясёт головой, коробка докачивает вокруг линии бортика
    final tubSway = <double>[];
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      tubSway.add(sway(tester));
    }
    expect(swayLayer(tester).alignment, BathScene.tubPivot);
    expect(tubSway.any((k) => k > 0.01), isTrue);
    expect(tubSway.any((k) => k < -0.01), isTrue);
    expect(tubSway.every((k) => k.abs() <= BathScene.tubSway), isTrue);

    // доиграл — ещё улыбается среди пузырей, и только потом пар
    bearDone(tester);
    await wait(tester, BathScene.settleTime - 0.1);
    expect(steps.last, BathStep.shake);
    expect(sway(tester), 0);
    await wait(tester, 0.15);
    expect(steps.last, BathStep.tubOut);

    // снова пар — на коврике: в рост, руки свободны, пены поверх нет
    await wait(tester, 0.4);
    expect(steps.last, BathStep.rugIn);
    expect(bear(tester).seated, isFalse);
    expect(bear(tester).arms, isNull);
    expect(tubFront(), findsNothing);

    // отряхивается «как собачка»: «Встряхнулся» рига (зажмурился, уши и
    // капюшон хлопают) и вся коробка качается вокруг стоп
    await wait(tester, 0.45);
    expect(steps.last, BathStep.rugShake);
    expect(cue.face, BearFace.bonusShake);
    expect(shown, [BearFace.laugh, BearFace.bonusShake, BearFace.bonusShake]);
    expect(washed, 0);
    final rugSway = <double>[];
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      rugSway.add(sway(tester));
    }
    expect(swayLayer(tester).alignment, BathScene.rugPivot);
    // сильно: верх уходит не меньше чем на 3 % роста в обе стороны
    expect(rugSway.reduce((a, b) => a > b ? a : b), greaterThan(0.03));
    expect(rugSway.reduce((a, b) => a < b ? a : b), lessThan(-0.03));
    // и плавно затихает: к концу срока коробка стоит ровно
    expect(rugSway.last, 0);
    expect(steps.last, BathStep.rugShake);

    bearDone(tester);
    await wait(tester, 0.05);
    expect(steps.last, BathStep.stand);
    expect(washed, 1);
    expect(sway(tester), 0);
    expect(aborted, 0);
    expect(steps, [
      BathStep.vanish,
      BathStep.tubIn,
      BathStep.giggle,
      BathStep.shake,
      BathStep.tubOut,
      BathStep.rugIn,
      BathStep.rugShake,
      BathStep.stand,
    ]);

    // частицы догорают — тикер встаёт
    await wait(tester, 4);
    expect(washed, 1);
  });

  testWidgets('девочка: без лапок — мимика и то же отряхивание всем телом', (
    tester,
  ) async {
    await tester.pumpWidget(bath(skin: BearSkin.girl));
    await tester.pumpWidget(bath(skin: BearSkin.girl, run: 1));
    final arms = <BearArmPose?>[];
    var rugSway = 0.0;
    for (var i = 0; i < 60 * 16; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      arms.add(bear(tester).arms);
      if (steps.last == BathStep.rugShake) {
        rugSway = rugSway > sway(tester).abs() ? rugSway : sway(tester).abs();
      }
      if (steps.last == BathStep.stand) break;
    }
    // ⚠ лапок девочки пока нет — команд лапкам не уходит вовсе
    expect(arms.whereType<BearArmPose>(), isEmpty);
    expect(shown, [BearFace.laugh, BearFace.bonusShake, BearFace.bonusShake]);
    // её клип на коврике — без дрожи; всем телом её качает сцена
    expect(rugSway, greaterThan(0.03));
    expect(washed, 1);
  });

  testWidgets(
    'мишка не доиграл (файл не загрузился) — купание всё равно кончается',
    (tester) async {
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(run: 1));
      await wait(tester, 16);
      expect(steps.last, BathStep.stand);
      expect(soaked, 1);
      expect(washed, 1);
    },
  );

  testWidgets('пока купается, новые нажатия не считаются', (tester) async {
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 1);
    await tester.pumpWidget(bath(run: 2));
    await wait(tester, 1);
    await tester.pumpWidget(bath(run: 3));
    await wait(tester, 16);
    expect(steps.where((s) => s == BathStep.vanish), hasLength(1));
    expect(washed, 1);

    // кончилось — следующее нажатие снова купает
    await tester.pumpWidget(bath(run: 4));
    expect(steps.last, BathStep.vanish);
  });

  testWidgets('сцену сняли посреди купания — об этом узнаёт главный экран', (
    tester,
  ) async {
    // стоит на коврике — снимать нечего
    await tester.pumpWidget(bath());
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(aborted, 0);

    // купается — один раз, в конце того же кадра, в котором сцену сняли
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 1);
    expect(soaked, 1);
    await tester.pumpWidget(const SizedBox());
    expect(aborted, 1);
    await tester.pump();
    await tester.pump();
    expect(aborted, 1);
    expect(washed, 0);

    // докупался — снятая сцена ни о чём не говорит
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 16);
    expect(washed, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(aborted, 1);
  });

  testWidgets('стоящий мишка касания ловит, купающийся — нет', (tester) async {
    bool ignoring() => tester
        .widget<IgnorePointer>(
          find
              .ancestor(
                of: find.byType(RiveBearTrial),
                matching: find.byType(IgnorePointer),
              )
              .first,
        )
        .ignoring;
    await tester.pumpWidget(bath());
    expect(ignoring(), isFalse);
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 0.1);
    expect(ignoring(), isTrue);
    // и в ванне, пока трёт и хихикает
    await wait(tester, 1);
    expect(ignoring(), isTrue);
  });

  testWidgets('«убрать анимацию»: только переходы, купание то же', (
    tester,
  ) async {
    await tester.pumpWidget(bath(still: true));
    await tester.pumpWidget(bath(still: true, run: 1));
    var moved = 0.0;
    for (var i = 0; i < 60 * 16; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      moved = moved > sway(tester).abs() ? moved : sway(tester).abs();
    }
    expect(steps.last, BathStep.stand);
    expect(washed, 1);
    // без качания коробки
    expect(moved, 0);
  });

  group('Учёт купания на главном экране', () {
    test('«Искупаться» занята, пока купание идёт; засчитано один раз', () {
      final ticket = BathTicket();
      expect(ticket.start(), isTrue);
      expect((ticket.run, ticket.busy), (1, true));
      // второе нажатие, пока купается, — не считается
      expect(ticket.start(), isFalse);
      expect(ticket.run, 1);
      ticket.soak();
      expect(ticket.washes, 0);
      expect(ticket.finish(), isTrue);
      expect(ticket.busy, isFalse);
      // докупался — счётчик вырос: по нему раскрывается ряд колец
      expect(ticket.washes, 1);
      // кончилось — больше не засчитывается ни концом, ни уходом
      expect(ticket.finish(), isFalse);
      expect(ticket.cancel(), isFalse);
      expect(ticket.start(), isTrue);
      expect(ticket.run, 2);
    });

    test('ушли, когда мишка уже в ванне, — засчитано; на коврике — нет', () {
      final soaked = BathTicket()..start();
      soaked.soak();
      expect(soaked.cancel(), isTrue);
      expect(soaked.cancel(), isFalse);
      expect(soaked.finish(), isFalse);

      final dry = BathTicket()..start();
      expect(dry.cancel(), isFalse);
      expect(dry.busy, isFalse);
      // оборванное купание ряд колец не раскрывает (комната и так сменилась)
      expect((soaked.washes, dry.washes), (0, 0));
    });
  });

  group('Места в кадре ванной', () {
    test('мишка в ванне — того размера, что даёт камера ванной', () {
      // Середина ванны по глубине — между её передом (0,725 кадра) и
      // задней стеной; там всё мельче стоящего на коврике во столько раз,
      // во сколько эта линия пола ближе к точке схода. Камеру перемерили —
      // коробку в ванне надо перемерить тоже.
      final camera = cameraOf(RoomKind.bath);
      final tubFloor = (0.725 + camera.floorLine) / 2;
      final byCamera =
          (tubFloor - camera.eyeLine) / (camera.standLine - camera.eyeLine);
      final standing = bearScreenHeight * camera.artHeight;
      expect(
        BathScene.tubSide * camera.artWidth / standing,
        closeTo(byCamera, 0.02),
      );
      // и сидит посередине ванны (борта x 155–820)
      final centre = (BathScene.tubLeft + BathScene.tubSide / 2) * 941;
      expect(centre, closeTo((155 + 820) / 2, 2));
    });

    test('пузыри всплывают по бокам от головы, на мордочку не заходят', () {
      final face = BathScene.faceZone;
      const reach = BathScene.bubbleMaxR + BathScene.bubbleMaxSway;
      final [left, right] = BathScene.foamBands;
      expect(left.right + reach, lessThanOrEqualTo(face.left));
      expect(right.left - reach, greaterThanOrEqualTo(face.right));
      // полосы — на гребне пены, внутри бортов ванны (x 155–820)
      expect(left.left, greaterThan(155));
      expect(right.right, lessThan(820));
      // мордочка — посередине коробки мишка в ванне
      final centre = (BathScene.tubLeft + BathScene.tubSide / 2) * 941;
      expect(face.center.dx, closeTo(centre, 2));
    });

    test('качание коробки: вне срока — ноль, внутри — не больше размаха', () {
      const from = BathScene.rugSwayFrom;
      const to = BathScene.rugSwayTo;
      const amp = BathScene.rugSway;
      double at(double t) => BathScene.swayAt(t, from: from, to: to, amp: amp);
      expect(at(0), 0);
      expect(at(from), 0);
      expect(at(to), 0);
      expect(at(to + 1), 0);
      var peak = 0.0;
      var flips = 0;
      var last = 0.0;
      for (var t = from; t < to; t += 1 / 240) {
        final k = at(t);
        expect(k.abs(), lessThanOrEqualTo(amp));
        if (k * last < 0) flips++;
        if (k != 0) last = k;
        peak = peak > k.abs() ? peak : k.abs();
      }
      // почти весь размах и не меньше шести качаний туда-обратно
      expect(peak, greaterThan(amp * 0.9));
      expect(flips, greaterThanOrEqualTo(12));
      // начало и конец — плавные: первый кадр и последние 0,1 с — едва
      // заметны
      expect(at(from + 1 / 60).abs(), lessThan(amp * 0.25));
      expect(at(to - 0.1).abs(), lessThan(amp * 0.15));
    });

    test('передний слой закрывает мишка в ванне до низа коробки', () {
      final front = BathScene.tubFront;
      final boxBottom = BathScene.tubTop + BathScene.tubSide * 941 / 1672;
      // низ слоя ниже низа коробки — ноги и таз всегда за бортом
      expect(front.bottom, greaterThan(boxBottom));
      expect(front.left, lessThan(BathScene.tubLeft));
      expect(front.right, greaterThan(BathScene.tubLeft + BathScene.tubSide));
    });
  });
}
