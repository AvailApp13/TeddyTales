import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Купание в ванной (заказчик 01.12): коврик → пар → ванна (трёт капюшон и
/// хихикает, встряхивает головой) → пар → коврик (отряхивается) → гигиена.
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

  setUp(() {
    cue = BearFaceCue();
    shown = [];
    steps = [];
    soaked = 0;
    washed = 0;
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
        find.ancestor(of: find.byType(RiveBearTrial), matching: find.byType(Opacity)),
      )
      .opacity;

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

    bearDone(tester);
    await wait(tester, BathScene.settleTime + 0.05);
    expect(steps.last, BathStep.tubOut);

    // снова пар — на коврике: в рост, руки свободны, пены поверх нет
    await wait(tester, 0.4);
    expect(steps.last, BathStep.rugIn);
    expect(bear(tester).seated, isFalse);
    expect(bear(tester).arms, isNull);
    expect(tubFront(), findsNothing);

    // отряхивается дрожью «грязнули»
    await wait(tester, 0.45);
    expect(steps.last, BathStep.rugShake);
    final shake = bear(tester).loopWindow!;
    expect(shake.loop, 'mood_dirty');
    expect((shake.from, shake.to), (5.8, 7.2));
    expect(washed, 0);

    bearDone(tester);
    await wait(tester, 0.05);
    expect(steps.last, BathStep.stand);
    expect(washed, 1);
    expect(shown, [BearFace.laugh, BearFace.bonusShake]);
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

  testWidgets('девочка: без лапок — только мимика, её отряхивание', (
    tester,
  ) async {
    await tester.pumpWidget(bath(skin: BearSkin.girl));
    await tester.pumpWidget(bath(skin: BearSkin.girl, run: 1));
    final arms = <BearArmPose?>[];
    for (var i = 0; i < 60 * 16; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      arms.add(bear(tester).arms);
      if (steps.last == BathStep.rugShake) {
        expect(bear(tester).loopWindow!.from, 6.1);
        expect(bear(tester).loopWindow!.to, 8.2);
      }
      if (steps.last == BathStep.stand) break;
    }
    // ⚠ лапок девочки пока нет — команд лапкам не уходит вовсе
    expect(arms.whereType<BearArmPose>(), isEmpty);
    expect(shown, [BearFace.laugh, BearFace.bonusShake]);
    expect(washed, 1);
  });

  testWidgets('мишка не доиграл (файл не загрузился) — купание всё равно кончается', (
    tester,
  ) async {
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 16);
    expect(steps.last, BathStep.stand);
    expect(soaked, 1);
    expect(washed, 1);
  });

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

  testWidgets('стоящего мишка можно погладить, купающегося — нет', (
    tester,
  ) async {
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
    await wait(tester, 16);
    expect(steps.last, BathStep.stand);
    expect(washed, 1);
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
      expect(ticket.finish(), isTrue);
      expect(ticket.busy, isFalse);
      // кончилось — больше не засчитывается ни концом, ни уходом
      expect(ticket.finish(), isFalse);
      expect(ticket.cancel(), isFalse);
      expect(ticket.start(), isTrue);
      expect(ticket.run, 2);
    });

    test('ушли, когда мишек уже в ванне, — засчитано; на коврике — нет', () {
      final soaked = BathTicket()..start();
      soaked.soak();
      expect(soaked.cancel(), isTrue);
      expect(soaked.cancel(), isFalse);
      expect(soaked.finish(), isFalse);

      final dry = BathTicket()..start();
      expect(dry.cancel(), isFalse);
      expect(dry.busy, isFalse);
    });
  });

  group('Места в кадре ванной', () {
    test('мишек в ванне — на 0,6 от стоящего, середина ванны', () {
      // по камере: середина ванны по глубине на линии пола ≈0,698
      expect(BathScene.tubSide * 941 / 836, closeTo(0.6, 0.02));
      final centre = (BathScene.tubLeft + BathScene.tubSide / 2) * 941;
      expect(centre, closeTo(487, 2));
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
