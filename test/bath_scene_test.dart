import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/bath_layers.dart';
import 'package:teddy_tales/game/rig_clips.dart';
import 'package:teddy_tales/game/room_camera.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/widgets/bath_curtain.dart';
import 'package:teddy_tales/widgets/bath_fx.dart';
import 'package:teddy_tales/widgets/bath_scene.dart';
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

  testWidgets('мальчик: шаги по порядку, шторка, лапки, мимика цепочкой', (
    tester,
  ) async {
    await tester.pumpWidget(bath());
    // стоит на коврике: в рост, шторка закрыта, борт с пеной — всегда
    expect(bear(tester).seated, isFalse);
    expect(curtain(tester).open, 0);
    expect(find.byKey(BathScene.tubFrontKey), findsOneWidget);
    expect(steps, isEmpty);
    final rive = tester.state(find.byType(RiveBearTrial));

    await tester.pumpWidget(bath(run: 1));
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

    // «Смех» доиграл — «Щекотка», пока трут под мышками
    await wait(tester, 0.45);
    bearDone(tester);
    await wait(tester, 0.05);
    expect(cue.face, BearFace.tickle);

    // подержал лапки — опускает
    await wait(
      tester,
      BathScene.upHoldAt - BathScene.armsRest + BathScene.cheerHold - 0.47,
    );
    final down = bear(tester).arms!;
    expect(down.at, BathScene.upHoldAt);
    expect(down.to, BathScene.upTo);
    expect(down.serial, up.serial + 1);

    // встряхивание ждёт, пока «Щекотка» доиграет, — не обрывает её
    await wait(tester, 0.75);
    expect(steps.last, BathStep.cheer);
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

    // доиграл — ещё улыбается среди пузырей, и только потом шторка
    bearDone(tester);
    await wait(tester, BathScene.settleTime - 0.1);
    expect(steps.last, BathStep.shake);
    expect(curtain(tester).open, 1);
    await wait(tester, 0.15);
    expect(steps.last, BathStep.close);
    expect(curtain(tester).open, 0);
    expect(curtain(tester).duration, BathScene.closeTime);
    // пока шторка едет — мишка ещё в ванне
    await wait(tester, BathScene.closeTime);
    expect(bear(tester).seated, isTrue);

    // задёрнута (и низ догнал) — пар у коврика: в рост, руки свободны
    await wait(tester, BathScene.closeStep - BathScene.closeTime + 0.02);
    expect(steps.last, BathStep.rugIn);
    expect(bear(tester).seated, isFalse);
    expect(bear(tester).arms, isNull);
    expect(tester.state(find.byType(RiveBearTrial)), same(rive));

    // отряхивается «как собачка»: «Встряхнулся» рига и вся коробка
    // качается вокруг стоп
    await wait(tester, BathScene.appearTime + 0.05);
    expect(steps.last, BathStep.rugShake);
    expect(cue.face, BearFace.bonusShake);
    expect(shown, [
      BearFace.laugh,
      BearFace.tickle,
      BearFace.bonusShake,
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

  testWidgets('в риге есть «Ура» с локтями — лапки им', (tester) async {
    RigClips.debugProbe = (asset, clip) async =>
        asset == kBoyFaceV2Asset && clip == BathScene.cheerClip;
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    final arms = <BearArmPose>[];
    for (var i = 0; i < 60 * 9; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      final a = bear(tester).arms;
      if (a != null && (arms.isEmpty || arms.last != a)) arms.add(a);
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
    expect(shown, [
      BearFace.laugh,
      BearFace.tickle,
      BearFace.bonusShake,
      BearFace.bonusShake,
    ]);
    expect(rugSway, greaterThan(0.03));
    expect(washed, 1);
  });

  testWidgets('купание ≈11,5 с, в ванне на виду ≈9 с (клипы доигрывают)', (
    tester,
  ) async {
    // мишка доигрывает каждую эмоцию за длину её клипа (риг мальчика)
    const clip = {
      BearFace.laugh: 4.2,
      BearFace.tickle: 2.5,
      BearFace.bonusShake: 1.4,
    };
    await tester.pumpWidget(bath());
    await tester.pumpWidget(bath(run: 1));
    var t = 0.0;
    var faceAt = 0.0;
    var faces = 0;
    double? openAt, closedAt, washedAt;
    for (var i = 0; i < 60 * 16 && washedAt == null; i++) {
      await tester.pump(const Duration(microseconds: 16667));
      t += 1 / 60;
      if (shown.length != faces) {
        faces = shown.length;
        faceAt = t;
      }
      final face = cue.face;
      if (face != null && t - faceAt >= clip[face]!) {
        bearDone(tester);
        faceAt = double.infinity;
      }
      if (openAt == null && steps.last == BathStep.open) openAt = t;
      if (closedAt == null && steps.last == BathStep.rugIn) closedAt = t;
      if (washed == 1) washedAt = t;
    }
    // от «Искупаться» до конца отряхивания
    expect(washedAt, inInclusiveRange(10.8, 12.2));
    // в ванне: от начала шторки до задёрнутой (на виду — без краёв хода)
    expect(closedAt! - openAt!, inInclusiveRange(9.0, 10.4));
    expect(steps.last, BathStep.stand);
  });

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
      // появляется и прячется плавно
      expect(BathScene.brushAt(BathStep.scrubBack, 0)!.opacity, 0);
      expect(
        BathScene.brushAt(
          BathStep.scrubBack,
          BathScene.scrubTime - 1e-3,
        )!.opacity,
        lessThan(0.05),
      );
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
      for (var t = BathScene.sidesFrom + 1e-3;
          t < BathScene.sidesTo;
          t += 0.01) {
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
