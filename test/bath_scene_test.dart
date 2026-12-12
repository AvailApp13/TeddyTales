// Грузит настоящий риг мишки (rive_native) — метка «rive», см. dart_test.yaml.
@Tags(['rive'])
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/bath_layers.dart';
import 'package:teddy_tales/game/rig_clips.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
import 'package:teddy_tales/widgets/bath_curtain.dart';
import 'package:teddy_tales/widgets/bath_fx.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';

/// Купание в ванной (заказчик 01.12–03.12): коврик → пар → ванна за
/// шторкой → шторка открывается (пузыри, пена) → щётка трёт спину → лапки
/// вверх, щётка под мышками → встряхнулся → шторка закрывается → пар →
/// коврик (отряхивается «как собачка») → гигиена.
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
    // в риге «Ура» с локтями пока нет — прежний подъём лапок
    RigClips.debugProbe = (_, _) async => false;
  });
  tearDown(() {
    cue.dispose();
    RigClips.debugProbe = null;
  });

  /// [overKp] — сверх КП показано («Ура» и подъём лапок, «Восторг»,
  /// «Радость»; заказчик 11.12 их скрыл, `docs/over-kp.md`). По умолчанию —
  /// как у игроков: скрыто.
  Widget bath({
    int run = 0,
    BearSkin skin = BearSkin.boy,
    bool still = false,
    double grownScale = kFirstStepsGrownBearScale,
    bool overKp = false,
    BabyLook? baby,
  }) {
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
                  grownScale: grownScale,
                  run: run,
                  overKpShown: overKp,
                  babyLook: baby,
                  tubScale: baby != null ? BabyBody.headScale : 1,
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

  BathCurtain curtain(WidgetTester tester) => tester.widget<BathCurtain>(
    find.descendant(
      of: find.byKey(BathScene.curtainKey),
      matching: find.byType(BathCurtain),
    ),
  );

  /// Ключи слоёв сцены снизу вверх.
  List<Key?> layers(WidgetTester tester) => tester
      .widget<Stack>(
        find
            .descendant(
              of: find.byType(BathScene),
              matching: find.byType(Stack),
            )
            .first,
      )
      .children
      .map((w) => w.key)
      .toList();

  Future<void> wait(WidgetTester tester, double seconds) async {
    final frames = (seconds * 60).round();
    for (var i = 0; i < frames; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
  }

  testWidgets('сверх КП скрыто: мальчик — лапки на бортике, «Смех», '
      '«Улыбка», «Смех»; шаги и сроки те же', (tester) async {
    // «Ура» в риге есть — всё равно не поднимает и не спрашивает о нём
    var asked = 0;
    RigClips.debugProbe = (_, _) async {
      asked++;
      return true;
    };
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    // мишка доигрывает каждую эмоцию за длину её клипа (риг мальчика)
    const clip = {
      BearFace.laugh: 4.2,
      BearFace.tenderness: 3.6,
      BearFace.bonusShake: 1.4,
    };
    const rim = BearArmPose('paw_up_both', at: BathScene.armsRest, serial: 1);
    final arms = <BearArmPose?>[];
    var t = 0.0;
    var faceAt = 0.0;
    var faces = 0;
    for (var i = 0; i < 60 * 20 && steps.last != BathStep.stand; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      t += 1 / 60;
      final a = bear(tester).arms;
      if (arms.isEmpty || arms.last != a) arms.add(a);
      if (shown.length != faces) {
        faces = shown.length;
        faceAt = t;
      }
      final face = cue.face;
      if (face != null && t - faceAt >= clip[face]!) {
        bearDone(tester);
        faceAt = double.infinity;
      }
    }
    expect(asked, 0);
    // в ванне — только поза на бортике (не жест), на коврике рук нет
    expect(arms, [null, rim, null]);
    expect(steps, [
      BathStep.vanish,
      BathStep.open,
      BathStep.scrubBack,
      BathStep.cheer,
      BathStep.shake,
      BathStep.close,
      BathStep.rugIn,
      BathStep.rugShake,
      BathStep.stand,
    ]);
    expect(shown, [
      BearFace.laugh,
      BearFace.tenderness,
      BearFace.laugh,
      BearFace.bonusShake,
    ]);
    expect(shown.whereType<BearFace>().where((f) => f.isOverKp), isEmpty);
    expect(washed, 1);
  });

  test('сверх КП скрыто: мимика купания — только эмоции КП (заказчик 11.12)', () {
    expect(BathScene.kpFaces, [BearFace.laugh, BearFace.tenderness]);
    expect(BathScene.kpFinalFace, BearFace.laugh);
    for (final face in [...BathScene.kpFaces, BathScene.kpFinalFace]) {
      expect(face.isOverKp, isFalse, reason: face.name);
    }
    // по общему переключателю — то же
    if (!kOverKpShown) {
      expect(BathScene.faces, BathScene.kpFaces);
      expect(BathScene.finalFace, BathScene.kpFinalFace);
    }
    // «Любовь» (3,6 с) ждёт конца клипа, а не своего [BearFace.hold]
    expect(BathScene.faceLimit(BearFace.tenderness), greaterThan(3.6));
  });

  testWidgets('со сверх КП: мальчик — шаги по порядку, шторка, лапки, '
      'мимика цепочкой', (tester) async {
    await tester.pumpWidget(bath(overKp: true));
    // стоит на коврике: в рост, шторка закрыта, борт с пеной — всегда
    expect(bear(tester).seated, isFalse);
    expect(curtain(tester).open, 0);
    expect(find.byKey(BathScene.tubFrontKey), findsOneWidget);
    expect(steps, isEmpty);
    final rive = tester.state(find.byType(RiveBearTrial));

    await tester.pumpWidget(bath(run: 1, overKp: true));
    expect(steps, [BathStep.vanish]);

    // тает в облачке пара
    await wait(tester, 0.3);
    expect(opacity(tester), lessThan(0.1));
    expect(soaked, 0);
    expect(curtain(tester).open, 0);

    // в ванне за закрытой шторкой: сидит, лапки на бортике (30°), виден
    // сразу — его прячет шторка; шторка поехала; хохочет
    await wait(tester, 0.1);
    expect(steps.last, BathStep.open);
    expect(soaked, 1);
    expect(bear(tester).seated, isTrue);
    expect(bear(tester).tuckArms, isFalse);
    expect(opacity(tester), 1);
    expect(
      bear(tester).arms,
      const BearArmPose('paw_up_both', at: BathScene.armsRest, serial: 1),
    );
    expect(curtain(tester).open, 1);
    expect(curtain(tester).duration, BathCurtain.openTime);
    expect(cue.face, BearFace.laugh);
    // мишка тот же — переехал, а не загрузился заново
    expect(tester.state(find.byType(RiveBearTrial)), same(rive));

    // шторка открылась — щётка за спиной
    await wait(tester, BathScene.openTime);
    expect(steps.last, BathStep.scrubBack);
    await wait(tester, BathScene.scrubTime);
    expect(steps.last, BathStep.cheer);
    // лапки вверх (в риге нет «Ура» — прежний подъём), до места, где держит
    final up = bear(tester).arms!;
    expect(up.clip, 'paw_up_both');
    expect(up.at, BathScene.armsRest);
    expect(up.to, BathScene.upHoldAt);

    // «Смех» доиграл — «Восторг», пока трут под мышками
    await wait(tester, 0.45);
    bearDone(tester);
    await wait(tester, 0.05);
    expect(cue.face, BearFace.delight);

    // подержал лапки — опускает
    await wait(
      tester,
      BathScene.upHoldAt - BathScene.armsRest + BathScene.cheerHold - 0.47,
    );
    final down = bear(tester).arms!;
    expect(down.at, BathScene.upHoldAt);
    expect(down.to, BathScene.upTo);
    expect(down.serial, up.serial + 1);

    // «Радость» ждёт, пока «Восторг» доиграет, — не обрывает его
    await wait(tester, 0.75);
    expect(steps.last, BathStep.cheer);
    bearDone(tester);
    await wait(tester, 0.05);
    // доиграл — сразу «Радость» среди пузырей (встряхивания в ванне нет,
    // коробка не качается), и только потом шторка
    expect(steps.last, BathStep.shake);
    expect(cue.face, BathScene.overKpFinalFace);
    final tubSway = <double>[];
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      tubSway.add(sway(tester));
    }
    expect(swayLayer(tester).alignment, BathScene.tubPivot);
    expect(tubSway.every((k) => k == 0), isTrue);
    await wait(tester, BathScene.settleTime - 0.1 - 0.5);
    expect(steps.last, BathStep.shake);
    expect(cue.face, BathScene.overKpFinalFace);
    expect(curtain(tester).open, 1);
    await wait(tester, 0.15);
    expect(steps.last, BathStep.close);
    expect(curtain(tester).open, 0);
    expect(curtain(tester).duration, BathScene.closeTime);
    // пока шторка едет — мишка ещё в ванне
    await wait(tester, BathScene.closeTime);
    expect(bear(tester).seated, isTrue);

    // «Радость» видна, пока шторка едет, — её не обрывают
    expect(shown.last, BathScene.overKpFinalFace);

    // задёрнута (и низ догнал) — пар у коврика: в рост, руки свободны;
    // «Встряхнулся» начинается, пока мишка ещё не виден, — «Радость» уходит
    // в покой невидимо, без качания
    await wait(tester, BathScene.closeStep - BathScene.closeTime + 0.02);
    expect(steps.last, BathStep.rugIn);
    expect(bear(tester).seated, isFalse);
    expect(bear(tester).arms, isNull);
    expect(tester.state(find.byType(RiveBearTrial)), same(rive));
    expect(cue.face, BearFace.bonusShake);
    expect(opacity(tester), lessThan(0.25));
    expect(sway(tester), 0);

    // отряхивается «как собачка»: «Встряхнулся» рига и вся коробка
    // качается вокруг стоп — как только проявился
    await wait(tester, BathScene.appearTime + 0.05);
    expect(steps.last, BathStep.rugShake);
    expect(opacity(tester), 1);
    expect(cue.face, BearFace.bonusShake);
    expect(shown, [
      BearFace.laugh,
      BearFace.delight,
      BathScene.overKpFinalFace,
      BearFace.bonusShake,
    ]);
    expect(washed, 0);
    final rugSway = <double>[];
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      rugSway.add(sway(tester));
    }
    expect(swayLayer(tester).alignment, BathScene.rugPivot);
    expect(rugSway.reduce(math.max), greaterThan(0.03));
    expect(rugSway.reduce(math.min), lessThan(-0.03));
    expect(rugSway.last, 0);
    expect(steps.last, BathStep.rugShake);

    bearDone(tester);
    await wait(tester, 0.05);
    expect(steps.last, BathStep.stand);
    expect(washed, 1);
    expect(sway(tester), 0);
    expect(aborted, 0);
    expect(curtain(tester).open, 0);
    expect(steps, [
      BathStep.vanish,
      BathStep.open,
      BathStep.scrubBack,
      BathStep.cheer,
      BathStep.shake,
      BathStep.close,
      BathStep.rugIn,
      BathStep.rugShake,
      BathStep.stand,
    ]);

    // частицы догорают — тикер встаёт, второй раз не засчитывается
    await wait(tester, 5);
    expect(washed, 1);
  });

  testWidgets('со сверх КП: в риге есть «Ура» с локтями — лапки им', (
    tester,
  ) async {
    RigClips.debugProbe = (asset, clip) async =>
        asset == kBoyFaceV2Asset && clip == BathScene.cheerClip;
    await tester.pumpWidget(bath(overKp: true));
    await tester.pumpWidget(bath(run: 1, overKp: true));
    final arms = <BearArmPose>[];
    // кадр, с которого идёт каждая команда лапкам, — от начала шага «Ура»
    final at = <int>[];
    int? cheerFrame;
    for (var i = 0; i < 60 * 9; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      if (cheerFrame == null &&
          steps.isNotEmpty &&
          steps.last == BathStep.cheer) {
        cheerFrame = i;
      }
      final a = bear(tester).arms;
      if (a != null && (arms.isEmpty || arms.last != a)) {
        arms.add(a);
        at.add(i - (cheerFrame ?? i));
      }
    }
    expect(arms, [
      const BearArmPose('paw_up_both', at: BathScene.armsRest, serial: 1),
      const BearArmPose(
        'paw_cheer_both',
        at: BathScene.cheerFrom,
        to: BathScene.cheerHoldAt,
        serial: 2,
      ),
      const BearArmPose(
        'paw_cheer_both',
        at: BathScene.cheerHoldAt,
        to: BathScene.cheerTo,
        serial: 3,
      ),
    ]);
    // опускает в тот же миг шага, что и прежним подъёмом (сроки купания
    // проверены 03.12 и не меняются), — после того, как щётка ушла
    final old = BathScene.cheerArms(false);
    final down =
        (BathScene.cheerHoldAt - BathScene.cheerFrom + BathScene.cheerHold) *
        60;
    expect(at[2], closeTo(down, 1.5));
    expect(
      down / 60,
      closeTo(old.holdAt - old.from + BathScene.cheerHold, 0.02),
    );
    expect(down / 60, greaterThanOrEqualTo(BathScene.sidesTo));
  });

  testWidgets('девочка: без лапок — щётка, мимика и то же отряхивание', (
    tester,
  ) async {
    await tester.pumpWidget(bath(skin: BearSkin.girl));
    await tester.pumpWidget(bath(skin: BearSkin.girl, run: 1));
    final arms = <BearArmPose?>[];
    var rugSway = 0.0;
    for (var i = 0; i < 60 * 20; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      arms.add(bear(tester).arms);
      if (steps.last == BathStep.rugShake) {
        rugSway = math.max(rugSway, sway(tester).abs());
      }
      if (steps.last == BathStep.stand) break;
    }
    // ⚠ лапок девочки пока нет — команд лапкам не уходит вовсе
    expect(arms.whereType<BearArmPose>(), isEmpty);
    expect(steps, contains(BathStep.cheer));
    // сверх КП скрыто: «Смех», «Любовь», «Смех» (без «Восторга» и
    // «Радости», заказчик 11.12)
    expect(shown, [
      BearFace.laugh,
      BearFace.tenderness,
      BathScene.kpFinalFace,
      BearFace.bonusShake,
    ]);
    expect(rugSway, greaterThan(0.03));
    expect(washed, 1);
  });

  // девочка — так же (заказчик 12.12: «Вариант №1», малышка девочки):
  // её риг в ванне и её малышка на коврике
  for (final skin in BearSkin.values) {
    testWidgets('малыш стадии 2 (12.12): на коврике малыш, в ванне риг ×0,8 '
        'вокруг подбородка без лапок; те же шаги и мимика, гигиена один раз '
        '— ${skin.name}', (tester) async {
      final frame = RoomFrame.of(scene, RoomKind.bath);
      final f = frame.rect;
      final side = BathScene.tubSide * f.width;
      final full = Rect.fromLTWH(
        f.left + BathScene.tubLeft * f.width,
        f.top + BathScene.tubTop * f.height,
        side,
        side,
      );
      Offset chin(Rect r) => r.topLeft + BathScene.tubChin * (r.width / 1024);
      Finder tubRig() => find.descendant(
        of: find.byKey(BathScene.bearKey),
        matching: find.byType(RiveBearTrial),
      );
      double rugOpacity() => tester
          .widget<Opacity>(
            find
                .ancestor(
                  of: find.byType(NurseryBaby),
                  matching: find.byType(Opacity),
                )
                .first,
          )
          .opacity;

      await tester.pumpWidget(bath(baby: BabyLook.sitting, skin: skin));
      // до купания — только малыш на коврике, рига в ванне нет
      expect(find.byType(NurseryBaby), findsOneWidget);
      expect(find.byKey(BathScene.bearKey), findsNothing);
      expect(rugOpacity(), 1);

      await tester.pumpWidget(bath(baby: BabyLook.sitting, skin: skin, run: 1));
      // риг в ванне ставится этой же сборкой, смех — после неё, в конце
      // кадра (его слышат оба: малыш на коврике и риг в ванне)
      expect(tubRig(), findsOneWidget);
      expect(shown, [BearFace.laugh]);
      final rig = tester.widget<RiveBearTrial>(tubRig());
      expect(rig.skin, skin);
      expect(tester.widget<NurseryBaby>(find.byType(NurseryBaby)).skin, skin);
      expect(rig.keepSkin, isTrue);
      expect(rig.seated, isTrue);
      expect(rig.arms, isNull);
      // ×0,8 вокруг подбородка: подбородок на прежней линии пены
      final tub = tester.getRect(find.byKey(BathScene.bearKey));
      expect(tub.width, closeTo(side * BabyBody.headScale, 0.01));
      expect(chin(tub).dx, closeTo(chin(full).dx, 0.01));
      expect(chin(tub).dy, closeTo(chin(full).dy, 0.01));

      var inTubRugHidden = true;
      var seenTub = false;
      for (var i = 0; i < 60 * 20 && steps.last != BathStep.stand; i++) {
        await tester.pump(const Duration(microseconds: 16667));
        final s = steps.last;
        if (s == BathStep.scrubBack || s == BathStep.cheer) {
          seenTub = true;
          // в ванне малыша на коврике не видно, лапок у рига в ванне нет
          if (rugOpacity() != 0) inTubRugHidden = false;
          expect(tester.widget<RiveBearTrial>(tubRig()).arms, isNull);
        }
      }
      expect(seenTub, isTrue);
      expect(inTubRugHidden, isTrue);
      expect(steps, [
        BathStep.vanish,
        BathStep.open,
        BathStep.scrubBack,
        BathStep.cheer,
        BathStep.shake,
        BathStep.close,
        BathStep.rugIn,
        BathStep.rugShake,
        BathStep.stand,
      ]);
      // по КП: «Смех», «Любовь», «Смех»; на коврике «Встряхнулся» сидя
      expect(shown, [
        BearFace.laugh,
        BearFace.tenderness,
        BathScene.kpFinalFace,
        BearFace.bonusShake,
      ]);
      expect(soaked, 1);
      expect(washed, 1);
      // купание кончилось — снова только малыш на коврике
      await tester.pump();
      expect(find.byKey(BathScene.bearKey), findsNothing);
      expect(rugOpacity(), 1);
    });
  }

  testWidgets('со сверх КП: девочка — «Смех», «Восторг», «Радость»', (
    tester,
  ) async {
    await tester.pumpWidget(bath(skin: BearSkin.girl, overKp: true));
    await tester.pumpWidget(bath(skin: BearSkin.girl, run: 1, overKp: true));
    final arms = <BearArmPose?>[];
    for (var i = 0; i < 60 * 20; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      arms.add(bear(tester).arms);
      if (steps.last == BathStep.stand) break;
    }
    expect(arms.whereType<BearArmPose>(), isEmpty);
    expect(shown, [
      BearFace.laugh,
      BearFace.delight,
      BathScene.overKpFinalFace,
      BearFace.bonusShake,
    ]);
    expect(washed, 1);
  });

  // мишка доигрывает каждую эмоцию за длину её клипа — по ригу своего героя
  // (bear_boy_v3.riv, bear_girl_v2.riv: «Смех» 4,2 и 4,0 с, «Встряхнулся»
  // 1,4 и 2,0 с; «Улыбка», «Восторг», «Радость» — одной длины)
  const clips = {
    BearSkin.boy: {
      BearFace.laugh: 4.2,
      BearFace.delight: 3.0,
      BearFace.tenderness: 3.6,
      BearFace.bonusShake: 1.4,
      BearFace.joy: 3.0,
    },
    BearSkin.girl: {
      BearFace.laugh: 4.0,
      BearFace.delight: 3.0,
      BearFace.tenderness: 3.6,
      BearFace.bonusShake: 2.0,
      BearFace.joy: 3.0,
    },
  };
  for (final (overKp, second) in [(false, false), (false, true), (true, false)]) {
    for (final skin in [BearSkin.boy, BearSkin.girl]) {
      testWidgets('купание ≈11 с, в ванне ≈9 с; радуется без пауз '
          '(клипы доигрывают) — ${skin.name}'
          '${overKp ? ', со сверх КП' : ''}'
          '${second ? ', второй вариант (КП 4.7)' : ''}', (tester) async {
        final clip = clips[skin]!;
        // (в ванне по КП — «Смех», «Любовь», «Смех»; вторым вариантом —
        // «Любовь», «Смех», «Любовь» (КП 4.7, заказчик 12.12); со сверх КП —
        // «Смех», «Восторг», «Радость»; «Встряхнулся» — на коврике)
        if (second) cue.variety.bath.debugNext = true;
        await tester.pumpWidget(bath(skin: skin, overKp: overKp));
        await tester.pumpWidget(bath(skin: skin, run: 1, overKp: overKp));
        var t = 0.0;
        var faceAt = 0.0;
        var faces = 0;
        double? openAt, closedAt, washedAt, doneAt;
        // сколько в ванне мишка был без эмоции: от «доиграл» до следующей
        var idle = 0.0;
        BearFace? atClose;
        for (var i = 0; i < 60 * 16 && washedAt == null; i++) {
          await tester.pump(const Duration(microseconds: 16667));
          t += 1 / 60;
          if (shown.length != faces) {
            faces = shown.length;
            faceAt = t;
            doneAt = null;
          }
          if (doneAt != null && openAt != null && closedAt == null) {
            idle = math.max(idle, t - doneAt);
          }
          final face = cue.face;
          if (face != null && t - faceAt >= clip[face]!) {
            bearDone(tester);
            faceAt = double.infinity;
            doneAt = t;
          }
          if (openAt == null && steps.last == BathStep.open) openAt = t;
          if (closedAt == null && steps.last == BathStep.rugIn) {
            closedAt = t;
            atClose = shown[shown.length - 2];
          }
          if (washed == 1) washedAt = t;
        }
        // от «Искупаться» до конца отряхивания (с «Любовью» вместо
        // «Восторга», заказчик 11.12, — до ≈12 с)
        expect(washedAt, inInclusiveRange(10.4, 12.2));
        // в ванне: от начала шторки до задёрнутой (заказчик: «секунд 7–10»;
        // на виду — без краёв хода шторки)
        // (с «Любовью», заказчик 11.12, — ≈9,8 с: в пределах «7–10»)
        expect(closedAt! - openAt!, inInclusiveRange(8.6, 10.0));
        // эмоция за эмоцией — следующая в том же кадре, где доиграла
        // прежняя; шторку задёргивают, пока мишка ещё радуется (последняя
        // не доиграла)
        expect(idle, lessThan(0.05));
        expect(
          atClose,
          overKp
              ? BathScene.overKpFinalFace
              : second
              ? BathScene.kpFinalFace2
              : BathScene.kpFinalFace,
        );
        if (!overKp) {
          final inTub = second
              ? [...BathScene.kpFaces2, BathScene.kpFinalFace2]
              : [...BathScene.kpFaces, BathScene.kpFinalFace];
          expect(shown.take(3), inTub);
          expect(shown.last, BearFace.bonusShake, reason: 'на коврике');
        }
        expect(steps.last, BathStep.stand);
      });
    }
  }

  testWidgets(
    'мишка не доиграл (файл не загрузился) — купание всё равно кончается',
    (tester) async {
      await tester.pumpWidget(bath());
      await tester.pumpWidget(bath(run: 1));
      await wait(tester, 18);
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
    await wait(tester, 18);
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
    await wait(tester, 18);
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
    // и в ванне, пока трут щёткой
    await wait(tester, 2);
    expect(ignoring(), isTrue);
  });

  testWidgets('стоящий мишка мельче общего роста по стадии, стопы на '
      'прежней линии; в ванне — прежнего размера', (tester) async {
    // Заказчик 07.12: взрослый вид в игровой и стоя в ванной мельче общего
    // роста; 08.12 — мальчик по стадиям, 12.12 — девочка так же
    // ([kGrownBearScale]); мишка в ванне, ванна и шторка — как были.
    final frame = RoomFrame.of(scene, RoomKind.bath);
    for (final k in kGrownBearScale.values) {
      await tester.pumpWidget(bath(grownScale: k));
      final r = tester.getRect(find.byKey(BathScene.bearKey));
      expect(r, frame.grownBearBox(k));
      expect(r.height, closeTo(frame.bearHeight * k, 0.01));
      expect(r.center.dx, closeTo(frame.bearCenterX, 0.01));
      expect(
        r.top + grownBearFeet * r.height,
        closeTo(frame.bearTop + grownBearFeet * frame.bearHeight, 0.01),
      );
    }
    // по умолчанию — как «Первые шаги», 0,80
    await tester.pumpWidget(bath());
    expect(
      tester.getRect(find.byKey(BathScene.bearKey)),
      frame.grownBearBox(0.80),
    );
    // в ванне — коробка ванны, от роста стоящего не зависит
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 2);
    final tub = tester.getRect(find.byKey(BathScene.bearKey));
    final f = frame.rect;
    expect(tub.width, closeTo(BathScene.tubSide * f.width, 0.01));
    expect(tub.left, closeTo(f.left + BathScene.tubLeft * f.width, 0.01));
  });

  testWidgets('«убрать анимацию»: только переходы, купание то же', (
    tester,
  ) async {
    await tester.pumpWidget(bath(still: true));
    await tester.pumpWidget(bath(still: true, run: 1));
    var moved = 0.0;
    for (var i = 0; i < 60 * 18; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      moved = math.max(moved, sway(tester).abs());
    }
    expect(steps.last, BathStep.stand);
    expect(washed, 1);
    // без качания коробки
    expect(moved, 0);
  });

  testWidgets('слои: мишек в ванне — под бортом и шторкой, на коврике — над '
      'всеми', (tester) async {
    await tester.pumpWidget(bath());
    const order = [
      BathScene.baseKey,
      BathScene.brushBackKey,
      BathScene.sideFoamKey,
      BathScene.foamKey,
      BathScene.foamFrontKey,
      BathScene.tubFrontKey,
      BathScene.fxTubKey,
      BathScene.curtainKey,
      BathScene.sinkKey,
      BathScene.toiletKey,
      BathScene.fxKey,
    ];
    List<Key?> scene() => [
      for (final k in layers(tester))
        if (k != BathScene.bearKey && k != BathScene.rugKey) k,
    ];
    int at(Key key) => layers(tester).indexOf(key);

    // на коврике: над умывальником, унитазом и ковриком, под частицами
    expect(scene(), order);
    expect(at(BathScene.bearKey), greaterThan(at(BathScene.toiletKey)));
    if (bathRug != null) {
      expect(at(BathScene.bearKey), greaterThan(at(BathScene.rugKey)));
    }
    expect(at(BathScene.bearKey), lessThan(at(BathScene.fxKey)));

    // в ванне: над щёткой за спиной и пеной у бортиков, под щёткой у бока,
    // бортом и шторкой
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, 0.4);
    expect(scene(), order);
    expect(at(BathScene.bearKey), greaterThan(at(BathScene.brushBackKey)));
    expect(at(BathScene.bearKey), greaterThan(at(BathScene.sideFoamKey)));
    expect(at(BathScene.bearKey), lessThan(at(BathScene.foamKey)));
    expect(at(BathScene.bearKey), lessThan(at(BathScene.tubFrontKey)));
    expect(at(BathScene.bearKey), lessThan(at(BathScene.curtainKey)));
    // пузыри из ванны — над бортом, под шторкой
    expect(at(BathScene.fxTubKey), greaterThan(at(BathScene.tubFrontKey)));
    expect(at(BathScene.fxTubKey), lessThan(at(BathScene.curtainKey)));
  });

  testWidgets('шторка открывается — из ванны сразу вырывается всплеск '
      'пузырей разных размеров, под шторкой, мимо мордочки', (tester) async {
    BathFx fx(Key key) =>
        (tester
                    .widget<CustomPaint>(
                      find.descendant(
                        of: find.byKey(key),
                        matching: find.byType(CustomPaint),
                      ),
                    )
                    .painter!
                as BathFxPainter)
            .fx;
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    await wait(tester, BathScene.vanishTime + 0.02);
    expect(steps.last, BathStep.open);
    final frame = RoomFrame.of(scene, RoomKind.bath).rect;
    final unit = frame.width / 941;
    Rect sceneRect(Rect r) => Rect.fromLTRB(
      frame.left + r.left * unit,
      frame.top + r.top / 1672 * frame.height,
      frame.left + r.right * unit,
      frame.top + r.bottom / 1672 * frame.height,
    );
    final face = sceneRect(BathScene.faceZone);
    final model = fx(BathScene.fxTubKey);
    // уже через 0,2 с — пузыри, раньше, чем шторка открыла мордочку
    await wait(tester, 0.2);
    expect(model.bubblesNow.length, greaterThanOrEqualTo(5));
    var big = 0;
    var small = 0;
    var hops = 0;
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      for (final b in model.bubblesNow) {
        // из ванны — под шторкой
        expect(b.tub, isTrue);
        // мордочку не задевают
        final dx = math.max(face.left - b.p.dx, b.p.dx - face.right);
        final dy = math.max(face.top - b.p.dy, b.p.dy - face.bottom);
        expect(math.max(dx, dy), greaterThanOrEqualTo(b.r - 1e-6));
        if (b.r >= 6.5 * unit) big++;
        if (b.r < 6 * unit) small++;
        // пузырики в щели у подбородка — под мордочкой
        if (b.p.dx > face.left && b.p.dx < face.right) hops++;
      }
    }
    expect(steps.last, BathStep.open);
    expect(model.bubblesNow.length, greaterThanOrEqualTo(15));
    expect(big, greaterThan(0));
    expect(small, greaterThan(0));
    expect(hops, greaterThan(0));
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

  group('Щётка', () {
    test('за спиной: сначала у левого плеча, потом у правого', () {
      final left = BathScene.brushAt(BathStep.scrubBack, 0.6)!;
      final right = BathScene.brushAt(BathStep.scrubBack, 1.8)!;
      expect(left.front, isFalse);
      expect(right.front, isFalse);
      expect(left.flip, isFalse);
      expect(right.flip, isTrue);
      expect(left.head.dx, lessThan(400));
      expect(right.head.dx, greaterThan(624));
      // ровно зеркально
      final mirror = BathScene.brushAt(
        BathStep.scrubBack,
        0.6 + BathScene.scrubTime / 2,
      )!;
      expect(mirror.head.dx, closeTo(1024 - left.head.dx, 1e-6));
      expect(mirror.angle, closeTo(-left.angle, 1e-9));
    });

    test('за спиной выходит из пены и уходит в неё, а не возникает и не '
        'тает в воздухе', () {
      final box = Rect.fromLTWH(
        BathScene.tubLeft * 941,
        BathScene.tubTop * 1672,
        BathScene.tubSide * 941,
        BathScene.tubSide * 941,
      );
      Offset frame(Offset p) => box.topLeft + p * (box.width / 1024);
      const half = BathScene.scrubTime / 2;
      // не тает: либо целиком, либо её нет
      for (var t = 0.0; t < BathScene.scrubTime; t += 0.005) {
        final pose = BathScene.brushAt(BathStep.scrubBack, t)!;
        expect(pose.opacity, anyOf(0.0, 1.0), reason: 't $t');
      }
      // в начале и в конце каждой стороны вся щётка с петлёй — за бортом
      // (верх бортика под пеной — y ≈925 кадра; петля — до 14 px за концом
      // ручки)
      for (final t in [0.0, 0.02, half - 0.02, half, half + 0.02]) {
        final pose = BathScene.brushAt(BathStep.scrubBack, t)!;
        expect(pose.out, lessThan(0.03), reason: 't $t');
        final head = frame(pose.head);
        final tail = frame(BathScene.brushTailAt(pose));
        expect(head.dy, greaterThan(1000), reason: 't $t: $head');
        expect(tail.dy, greaterThan(945), reason: 't $t: $tail');
      }
      // выходит плавно, без рывка: за кадр (1/60 с) выходит из пены не
      // больше чем на 8 % пути, щетина (с мазком) сдвигается не больше чем
      // на 18 px кадра
      for (var t = 0.0; t < BathScene.scrubTime - 1 / 60; t += 1 / 60) {
        // на смене стороны щётка переходит к другому плечу — под бортом
        if ((t < half) != (t + 1 / 60 < half)) continue;
        final a = BathScene.brushAt(BathStep.scrubBack, t)!;
        final b = BathScene.brushAt(BathStep.scrubBack, t + 1 / 60)!;
        expect((b.out - a.out).abs(), lessThan(0.08), reason: 't $t');
        expect(
          (frame(b.head) - frame(a.head)).distance,
          lessThan(18),
          reason: 't $t',
        );
      }
      // посередине стороны — у плеча: щетина у кромки пены, ручка над ней
      final midPose = BathScene.brushAt(BathStep.scrubBack, half / 2)!;
      expect(midPose.out, 1);
      final mid = frame(midPose.head);
      expect(mid.dx, lessThan(BathScene.faceZone.left));
      expect(mid.dy, lessThan(900));
      expect(frame(BathScene.brushTailAt(midPose)).dy, lessThan(800));
    });

    test('мажет: вверх-вниз, а не стоит', () {
      final ys = [
        for (var t = 0.3; t < 0.95; t += 0.02)
          BathScene.brushAt(BathStep.scrubBack, t)!.head.dy,
      ];
      expect(ys.reduce(math.max) - ys.reduce(math.min), greaterThan(70));
    });

    test('под мышками — перед боком, пока лапки подняты', () {
      expect(BathScene.brushAt(BathStep.cheer, 0.2), isNull);
      final left = BathScene.brushAt(BathStep.cheer, 0.9)!;
      final right = BathScene.brushAt(BathStep.cheer, 1.9)!;
      expect(left.front, isTrue);
      expect(right.front, isTrue);
      expect((left.right, right.right), (false, true));
      // у левого бока картинка зеркальная: ручка вниз и внутрь
      expect((left.flip, right.flip), (true, false));
      expect(BathScene.brushAt(BathStep.cheer, BathScene.sidesTo), isNull);
      // щётка уходит до того, как лапки начнут опускаться
      for (final rig in [true, false]) {
        final a = BathScene.cheerArms(rig);
        expect(
          BathScene.sidesTo,
          lessThanOrEqualTo(a.holdAt - a.from + BathScene.cheerHold),
        );
        // и лапки опущены до конца шага
        expect(
          a.holdAt - a.from + BathScene.cheerHold + (a.to - a.holdAt),
          lessThanOrEqualTo(BathScene.cheerTime),
        );
      }
    });

    test('у бока ручка уходит в пену перед грудью, щётка выходит из пены и '
        'уходит в неё, не тает', () {
      // артборд мишка в ванне → px кадра
      final box = Rect.fromLTWH(
        BathScene.tubLeft * 941,
        BathScene.tubTop * 1672,
        BathScene.tubSide * 941,
        BathScene.tubSide * 941,
      );
      Offset frame(Offset p) => box.topLeft + p * (box.width / 1024);
      // пена гребня перед грудью (`tub_front.png`): x 400–575, верх не ниже
      // y 893 — что под ней, закрыто бортом
      bool inCrest(Offset p) => p.dx > 400 && p.dx < 575 && p.dy > 893;
      const half = (BathScene.sidesTo - BathScene.sidesFrom) / 2;
      for (
        var t = BathScene.sidesFrom + 1e-3;
        t < BathScene.sidesTo;
        t += 0.01
      ) {
        final pose = BathScene.brushAt(BathStep.cheer, t)!;
        final head = frame(pose.head);
        final tail = frame(BathScene.brushTailAt(pose));
        expect(inCrest(tail), isTrue, reason: 't $t: конец ручки $tail');
        // ручка вниз и внутрь — к середине ванны
        expect(tail.dy, greaterThan(head.dy + 40), reason: 't $t');
        expect(
          (tail.dx - head.dx) * (pose.right ? -1 : 1),
          greaterThan(80),
          reason: 't $t',
        );
        // не тает: видна целиком, пока не ушла в пену
        expect(pose.opacity, 1, reason: 't $t');
      }
      // в начале и в конце у каждого бока щетина — в пене перед грудью
      for (final t in [
        BathScene.sidesFrom + 0.01,
        BathScene.sidesFrom + half - 0.01,
        BathScene.sidesFrom + half + 0.01,
        BathScene.sidesTo - 0.01,
      ]) {
        final head = frame(BathScene.brushAt(BathStep.cheer, t)!.head);
        expect(head.dx, inExclusiveRange(410, 565), reason: 't $t: $head');
        expect(head.dy, greaterThan(900), reason: 't $t: $head');
      }
      // посередине — у бока, под мышкой, над пеной
      final mid = frame(
        BathScene.brushAt(BathStep.cheer, BathScene.sidesFrom + half / 2)!.head,
      );
      expect(mid.dx, inExclusiveRange(330, 375));
      expect(mid.dy, inExclusiveRange(835, 870));
    });

    test('в других шагах щётки нет', () {
      for (final step in BathStep.values) {
        if (step == BathStep.scrubBack || step == BathStep.cheer) continue;
        expect(BathScene.brushAt(step, 0.8), isNull, reason: '$step');
      }
    });
  });

  group('Пена и пузыри', () {
    test('пена играет только вверх и наружу, бортик стоит', () {
      Offset crest(double u, double v, double t, {double level = 1}) =>
          BathScene.foamShift(
            BathScene.crestLumps,
            u,
            BathScene.foamWeight(u, v),
            t,
            level: level,
          );
      for (var t = 0.0; t < 8; t += 0.13) {
        for (var u = 0.0; u <= 1; u += 0.01) {
          for (final v in [0.0, 0.15, 0.2, 0.25, 0.3]) {
            expect(crest(u, v, t).dy, lessThanOrEqualTo(0), reason: '$u $v');
          }
        }
        // края гребня расходятся наружу, внутрь не отступают
        expect(crest(0.3, 0.25, t).dx, lessThanOrEqualTo(0));
        expect(crest(0.7, 0.25, t).dx, greaterThanOrEqualTo(0));
        for (var x = 196.0; x <= 788; x += 4) {
          for (final y in [820.0, 860.0, 900.0]) {
            final d = BathScene.foamShift(
              BathScene.sideLumps,
              x,
              BathScene.sideFoamWeight(y),
              t,
            );
            expect(d.dy, lessThanOrEqualTo(0));
          }
        }
      }
      // бортик и низ борта не гнутся
      expect(BathScene.foamWeight(0.1, 0.3), 0);
      expect(BathScene.foamWeight(0.9, 0.3), 0);
      expect(BathScene.foamWeight(0.5, BathScene.foamBand), 0);
      expect(crest(0.5, BathScene.foamBand, 1.3), Offset.zero);
      expect(BathScene.sideFoamWeight(BathScene.sideFoamRim), 0);
      // гребень — целиком
      expect(BathScene.foamWeight(0.5, 0.15), 1);
      expect(BathScene.sideFoamWeight(850), 1);
      // пена стоит — сдвига нет
      expect(crest(0.5, 0.15, 1.3, level: 0), Offset.zero);
    });

    test('пена играет заметно: комья вразнобой, ≈1 раз в секунду, до '
        '6–14 px кадра', () {
      // верх гребня: подъём каждого кома и сдвиг на его середине
      final front = bathTubFront.rect;
      for (final k in BathScene.crestLumps) {
        final ys = [
          for (var t = 0.0; t < 10; t += 1 / 60)
            -BathScene.foamShift(
              BathScene.crestLumps,
              k.at,
              BathScene.foamWeight(k.at, 0.15),
              t,
            ).dy,
        ];
        final lo = ys.reduce(math.min);
        final hi = ys.reduce(math.max);
        final x = (front.left + k.at * front.width) * 941;
        expect(hi - lo, inInclusiveRange(6, 15), reason: 'ком у x $x');
        // ≈1 раз в секунду: сколько раз за 10 с поднимался
        var peaks = 0;
        for (var i = 1; i < ys.length - 1; i++) {
          if (ys[i] > ys[i - 1] && ys[i] >= ys[i + 1] && ys[i] > lo + 3) {
            peaks++;
          }
        }
        expect(peaks, inInclusiveRange(6, 15), reason: 'ком у x $x');
      }
      // у мордочки (x 420–520 кадра) — не выше 8 px: пена не наползает
      for (final k in BathScene.crestLumps) {
        final x = (front.left + k.at * front.width) * 941;
        if (x > 420 && x < 520) expect(k.lift, lessThanOrEqualTo(8));
      }
      // комья ходят вразнобой: соседние то вместе, то врозь
      var apart = 0.0;
      final [a, b, ...] = BathScene.crestLumps;
      for (var t = 0.0; t < 10; t += 0.05) {
        apart = math.max(apart, (a.rise(t) - b.rise(t)).abs());
      }
      expect(apart, greaterThan(0.5));
    });

    test('пена у бортиков вырезается из фона: пена — да, плитка и пузырь '
        'на стене — нет', () {
      // столбец 1 × 40: плитка, кольцо пузыря (3 px), плитка, пена, бортик
      const h = 40;
      final rgba = Uint8List(h * 4);
      void put(int y, int r, int g, int b) =>
          rgba.setRange(y * 4, y * 4 + 4, [r, g, b, 255]);
      for (var y = 0; y < h; y++) {
        if (y < 20) {
          put(y, 108, 143, 171);
        } else if (y < 34) {
          put(y, 245, 240, 236);
        } else {
          put(y, 219, 204, 197);
        }
      }
      for (var y = 6; y < 9; y++) {
        put(y, 240, 244, 248);
      }
      final out = BathSideFoam.cut(rgba, stride: 1, x0: 0, y0: 0, w: 1, h: h);
      int alpha(int y) => out[y * 4 + 3];
      // плитка и кольцо пузыря — прозрачно
      for (var y = 0; y < 16; y++) {
        expect(alpha(y), 0, reason: 'y $y');
      }
      // пена и бортик под ней — целиком
      for (var y = 24; y < h; y++) {
        expect(alpha(y), 255, reason: 'y $y');
      }
      expect(BathSideFoam.foamness(108, 143, 171), 0);
      expect(BathSideFoam.foamness(245, 240, 236), 1);
    });

    test('пена над ручкой щётки — в своём слое, над щёткой у бока', () {
      final fx = BathFx();
      addTearDown(fx.dispose);
      fx
        ..foamPuff(const Offset(10, 10), r: 10)
        ..foamPuff(const Offset(50, 50), r: 10, front: true);
      final [back, front] = fx.foamNow;
      expect((back.front, front.front), (false, true));
      // ручка уходит в пену у края гребня — у левого бока и у правого
      // одинаково от середины ванны
      const spot = BathScene.collarSpot;
      final centre = (BathScene.tubLeft + BathScene.tubSide / 2) * 941;
      expect(spot.dx, lessThan(centre));
      expect(spot.dy, inExclusiveRange(870, 900));
    });

    test('пузыри к мордочке не подходят — ни кольцом, ни покачиванием', () {
      final fx = BathFx()
        ..foam = BathScene.foamBands
        ..centre = BathScene.faceZone.center.dx
        ..face = BathScene.faceZone;
      addTearDown(fx.dispose);
      final face = BathScene.faceZone;
      for (var i = 0; i < 2000; i++) {
        if (i.isEven) {
          fx.bubble();
        } else {
          // из щётки у плеч и у боков, из пены у мордочки — всякие места
          fx.bubble(
            from: Offset(
              330 + fx.random.nextDouble() * 320,
              840 + 40.0 * (i % 3),
            ),
          );
        }
        fx.step(1 / 60, true);
        for (final b in fx.bubblesNow) {
          final dx = math.max(face.left - b.p.dx, b.p.dx - face.right);
          final dy = math.max(face.top - b.p.dy, b.p.dy - face.bottom);
          final out = math.max(dx, dy);
          expect(out, greaterThanOrEqualTo(b.r - 1e-6), reason: '${b.p}');
        }
      }
    });

    test('пузыри разных размеров и в конце лопаются', () {
      final fx = BathFx()
        ..foam = BathScene.foamBands
        ..centre = 487;
      addTearDown(fx.dispose);
      final radii = <double>[];
      for (var i = 0; i < 300; i++) {
        fx.bubble();
        radii.add(fx.bubblesNow.last.r);
        fx.step(1 / 60, true);
        if (fx.bubblesNow.length >= BathFx.maxBubbles - 1) break;
      }
      expect(radii.where((r) => r < 6), isNotEmpty);
      expect(radii.where((r) => r >= 14), isNotEmpty);
      // лопаются: вспышка кольца и капельки
      var pops = 0;
      for (var i = 0; i < 60 * 5; i++) {
        fx.step(1 / 60, true);
        pops = math.max(pops, fx.popsNow.length);
      }
      expect(pops, greaterThan(0));
      expect(fx.bubblesNow, isEmpty);
      fx.step(1, true);
      expect(fx.idle, isTrue);
    });

    test('пузырики у подбородка выпрыгивают из пены и лопаются, не доходя '
        'до мордочки; всплеск всплывает быстрее', () {
      final face = BathScene.faceZone;
      final fx = BathFx()
        ..centre = face.center.dx
        ..face = face;
      addTearDown(fx.dispose);
      for (var i = 0; i < 600; i++) {
        if (i % 3 == 0) {
          fx.bubble(
            from: Offset(
              face.left + 20 + fx.random.nextDouble() * (face.width - 40),
              894 + fx.random.nextDouble() * 10,
            ),
            low: true,
          );
        }
        fx.step(1 / 60, true);
        for (final b in fx.bubblesNow) {
          // в щели у подбородка — только под мордочкой
          if (b.p.dx > face.left && b.p.dx < face.right) {
            expect(b.p.dy - b.r, greaterThanOrEqualTo(face.bottom - 1e-6));
          }
        }
      }
      expect(fx.popsNow.length + fx.bubblesNow.length, greaterThan(0));
      // всплеск — в полтора раза быстрее обычного
      double rise(double boost) {
        final f = BathFx()..centre = 487;
        addTearDown(f.dispose);
        var sum = 0.0;
        for (var i = 0; i < 60; i++) {
          f.bubble(from: const Offset(300, 880), size: 1, boost: boost);
          sum -= f.bubblesNow.last.v.dy;
        }
        return sum;
      }

      expect(rise(1.5) / rise(1), closeTo(1.5, 0.12));
    });

    test('клубы пены — кусочки пены ванны, а не нарисованные шарики', () async {
      // «пена ванны»: светлая, с тенями
      final rec = PictureRecorder();
      final c = Canvas(rec);
      c.drawRect(
        const Rect.fromLTWH(0, 0, 300, 120),
        Paint()..color = const Color(0xFFF4EEEA),
      );
      for (var i = 0; i < 40; i++) {
        c.drawCircle(
          Offset(8.0 * i % 300, 20 + (i * 37) % 90),
          9,
          Paint()..color = const Color(0xFFD8CCC8),
        );
      }
      final src = await rec.endRecording().toImage(300, 120);
      final fx = BathFx();
      addTearDown(fx.dispose);
      expect(fx.foamReady, isFalse);
      await fx.useFoam(src, const Rect.fromLTWH(20, 10, 260, 100));
      expect(fx.foamReady, isTrue);
      // клуб стоит низом на своей точке, взбухая, растёт; на ткани ниже
      fx
        ..foamPuff(const Offset(100, 100), r: 20)
        ..foamPuff(const Offset(200, 100), r: 20, squash: 0.8, slide: 10);
      fx.step(0.02, true);
      final [loose, cloth] = fx.foamNow;
      final (early, _) = BathFx.foamRect(loose)!;
      fx.step(0.58, true);
      final (full, _) = BathFx.foamRect(loose)!;
      final (flat, _) = BathFx.foamRect(cloth)!;
      expect(full.width, greaterThan(early.width));
      expect(full.bottom, greaterThan(100));
      expect(full.top, lessThan(100));
      expect(flat.height / flat.width, lessThan(full.height / full.width));
      // рисуется спрайтом без ошибок
      final out = PictureRecorder();
      fx.paint(Canvas(out), layer: BathFxLayer.foam);
      out.endRecording().dispose();
      src.dispose();
    });

    test('шторка дошла до пузыря — он лопается', () {
      final fx = BathFx()..centre = 487;
      addTearDown(fx.dispose);
      fx
        ..bubble(from: const Offset(200, 700))
        ..bubble(from: const Offset(480, 700));
      fx.popWhere((p) => p.dx < 300);
      expect(fx.bubblesNow, hasLength(1));
      expect(fx.popsNow, hasLength(1));
    });

    test('клуб пены взбухает, держится и оседает', () {
      final fx = BathFx();
      addTearDown(fx.dispose);
      fx.foamPuff(const Offset(100, 100), r: 12, life: 2);
      final puff = fx.foamNow.single;
      fx.step(0.1, true);
      final (a1, g1, _) = puff.look;
      fx.step(0.4, true);
      final (a2, g2, s2) = puff.look;
      expect(a1, lessThan(a2));
      expect(g1, lessThan(g2));
      expect(s2, 0);
      fx.step(1.3, true);
      final (a3, _, s3) = puff.look;
      expect(a3, lessThan(0.5));
      expect(s3, greaterThan(0));
      fx.step(0.3, true);
      expect(fx.foamNow, isEmpty);
    });

    test('«убрать анимацию» — частиц нет', () {
      final fx = BathFx()..foam = BathScene.foamBands;
      addTearDown(fx.dispose);
      fx
        ..bubble()
        ..foamPuff(Offset.zero, r: 10);
      fx.step(1 / 60, false);
      expect(fx.idle, isTrue);
    });
  });

  group('Клип в риге', () {
    Uint8List riv(List<int> body) => Uint8List.fromList(body);
    List<int> named(String name) => [name.length, ...name.codeUnits];

    test('имя с длиной впереди находится, без него — нет', () async {
      final bytes = riv([
        ...List.filled(5000, 7),
        0x37,
        ...named('paw_cheer_both'),
        0,
        ...List.filled(300, 9),
      ]);
      expect(await RigClips.find(bytes, 'paw_cheer_both'), isTrue);
      expect(await RigClips.find(bytes, 'paw_up_both'), isFalse);
      // то же имя без длины — не клип
      final bare = riv([...List.filled(100, 1), ...'paw_cheer_both'.codeUnits]);
      expect(await RigClips.find(bare, 'paw_cheer_both'), isFalse);
    });

    test('имя на стыке кусков не теряется', () async {
      const chunk = 1 << 18;
      final name = named('paw_cheer_both');
      for (final shift in [1, 5, name.length - 1]) {
        final body = List<int>.filled(chunk * 2 + 1000, 3);
        final at = body.length - chunk - shift;
        body.setRange(at, at + name.length, name);
        expect(
          await RigClips.find(Uint8List.fromList(body), 'paw_cheer_both'),
          isTrue,
          reason: 'сдвиг $shift',
        );
      }
    });
  });

  group('Места в кадре ванной', () {
    test('мишка в ванне — того размера, что даёт камера ванной', () {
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

    test('полосы пены — на гребне, внутри бортов, мордочка — посередине', () {
      final [left, right] = BathScene.foamBands;
      expect(left.left, greaterThan(155));
      expect(right.right, lessThan(820));
      expect(left.right, lessThan(BathScene.faceZone.left));
      expect(right.left, greaterThan(BathScene.faceZone.right));
      final centre = (BathScene.tubLeft + BathScene.tubSide / 2) * 941;
      expect(BathScene.faceZone.center.dx, closeTo(centre, 2));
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
        peak = math.max(peak, k.abs());
      }
      expect(peak, greaterThan(amp * 0.9));
      expect(flips, greaterThanOrEqualTo(12));
      expect(at(from + 1 / 60).abs(), lessThan(amp * 0.25));
      expect(at(to - 0.1).abs(), lessThan(amp * 0.15));
    });

    test('передний слой закрывает мишка в ванне до низа коробки', () {
      final front = BathScene.tubFront;
      final boxBottom = BathScene.tubTop + BathScene.tubSide * 941 / 1672;
      expect(front.bottom, greaterThan(boxBottom));
      expect(front.left, lessThan(BathScene.tubLeft));
      expect(front.right, greaterThan(BathScene.tubLeft + BathScene.tubSide));
    });

    test('закрытая шторка прячет мишка в ванне целиком', () {
      // верх капюшона — ≈40 ед. артборда, бока с ушами и лапками на бортике
      // — внутри коробки; шторка от штанги до пола, от стены до стены
      final s = bathCurtain;
      final box = Rect.fromLTWH(
        BathScene.tubLeft * 941,
        BathScene.tubTop * 1672,
        BathScene.tubSide * 941,
        BathScene.tubSide * 941,
      );
      final hoodTop = box.top + 40 / 1024 * box.height;
      expect(s.left.top * 1672, lessThan(hoodTop));
      expect(s.left.left * 941, lessThan(box.left));
      expect(s.right.right * 941, greaterThan(box.right));
      // половинки внахлёст — посередине щели нет
      expect(s.left.right, greaterThan(s.right.left));
    });
  });
}
