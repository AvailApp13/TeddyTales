import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/bear/bear.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/play_toy.dart';
import 'package:teddy_tales/game/play_toys.dart';
import 'package:teddy_tales/game/room_kind.dart';
import 'package:teddy_tales/game/room_renders.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/play_scene.dart';
import 'package:teddy_tales/widgets/room_slot_layer.dart';

/// «Поиграть» (КП 4.3, 6.4; ТЗ аниматора `act_play`, стадии 2–5; заказчик
/// 12.12: «Да, делай „Поиграть“» — по раскадровке): только готовые клипы и
/// картинки игрушек комнаты, засчитано один раз через `playWithBear`.
void main() {
  late BearFaceCue cue;
  late PlayDirector play;
  var credits = 0;
  var ends = 0;

  void setUpPlay({Duration stepLimit = const Duration(seconds: 12)}) {
    cue = BearFaceCue();
    play = PlayDirector(
      vsync: const TestVSync(),
      cue: cue,
      stepLimit: stepLimit,
    );
    credits = 0;
    ends = 0;
  }

  void tearDownPlay() {
    play.dispose();
    cue.dispose();
  }

  bool start(
    PlayLook look, {
    String? toy = 'nursery.toy_right',
    bool reduced = false,
  }) => play.start(
    look: look,
    toySlot: toy,
    reduced: reduced,
    onCredit: () => credits++,
    onEnd: () => ends++,
  );

  group('Шаги сцены', () {
    testWidgets(
      'второй вариант (КП 4.7): «Прислушался» → №31 → «Смех», игрушка '
      '«зовёт» так же; первый раз после запуска — «Удивление»',
      (tester) async {
        setUpPlay();
        expect(start(PlayLook.child), isTrue);
        expect(cue.face, BearFace.surprised, reason: 'первый раз — основной');
        play.abort();
        cue.variety.play.debugNext = true;
        expect(start(PlayLook.child), isTrue);
        expect(cue.face, BearFace.bonusListen);
        final first = play.toyPoseAt(play.time.value + PlayDirector.hopLength / 2);
        expect(first, isNotNull, reason: 'игрушка зовёт и во втором варианте');
        play.bearDone();
        expect(cue.face, BearFace.touch, reason: 'шаг игры — ровно №31');
        expect(cue.userTap, isFalse);
        play.bearDone();
        expect(cue.face, BearFace.laugh);
        play.bearDone();
        expect(play.busy, isFalse);
        expect(credits, 1);
        // малыш стадии 2: «Прислушался» → «Смех»
        cue.variety.play.debugNext = true;
        expect(start(PlayLook.baby), isTrue);
        expect(cue.face, BearFace.bonusListen);
        play.bearDone();
        expect(cue.face, BearFace.laugh);
        play.bearDone();
        expect(credits, 2);
        tearDownPlay();
      },
    );

    testWidgets(
      '«ребёнок»: «Удивление» → №31 «Касание» → «Смех», засчитано в конце',
      (tester) async {
        setUpPlay();
        expect(start(PlayLook.child), isTrue);
        expect(play.busy, isTrue);
        expect(play.toySlot, 'nursery.toy_right');
        expect(cue.face, BearFace.surprised);
        // идёт сцена — второй раз не начинается
        expect(start(PlayLook.child), isFalse);
        play.bearDone();
        expect(cue.face, BearFace.touch);
        play.bearDone();
        expect(cue.face, BearFace.laugh);
        expect(credits, 0, reason: 'засчитывается в конце, не при нажатии');
        play.bearDone();
        expect(play.busy, isFalse);
        expect(play.toySlot, isNull);
        expect((credits, ends, play.credits), (1, 1, 1));
        // лишний «доиграл» после конца ничего не делает
        play.bearDone();
        expect(credits, 1);
        tearDownPlay();
      },
    );

    testWidgets('малыш стадии 2: «Удивление» → «Смех», без №31', (
      tester,
    ) async {
      setUpPlay();
      start(PlayLook.baby);
      expect(cue.face, BearFace.surprised);
      play.bearDone();
      expect(cue.face, BearFace.laugh);
      play.bearDone();
      expect(play.busy, isFalse);
      expect(credits, 1);
      tearDownPlay();
    });

    test('ни одной эмоции сверх КП', () {
      for (final look in PlayLook.values) {
        for (final face in PlayDirector.facesFor(look)) {
          expect(face.isOverKp, isFalse, reason: '$face');
        }
      }
    });

    testWidgets(
      'сняли до «Смеха» — не засчитано; во время «Смеха» — один раз',
      (tester) async {
        setUpPlay();
        start(PlayLook.child);
        play.bearDone(); // №31
        play.abort();
        expect(play.busy, isFalse);
        expect((credits, ends), (0, 1));

        start(PlayLook.child);
        play
          ..bearDone()
          ..bearDone(); // «Смех»
        play.abort();
        expect((credits, ends), (1, 2));
        play.abort();
        expect((credits, ends), (1, 2), reason: 'повторное снятие — ничего');
        tearDownPlay();
      },
    );

    testWidgets('кто-то показал своё — сцена снимается', (tester) async {
      setUpPlay();
      start(PlayLook.child);
      cue.show(BearFace.love); // плитка ленты, сцена роста, кухня…
      play.bearDone();
      expect(play.busy, isFalse);
      expect(credits, 0);
      expect(cue.face, BearFace.love);
      tearDownPlay();
    });

    testWidgets('мишка занят своим — первый клип ждёт, пока освободится', (
      tester,
    ) async {
      setUpPlay();
      final bear = Object();
      cue.reportBusy(bear, true);
      start(PlayLook.child);
      expect(cue.face, isNull, reason: 'поверх идущего не начинается');
      expect(play.step, -1);
      cue.reportBusy(bear, false);
      play.bearDone();
      expect(cue.face, BearFace.surprised);
      play.abort();

      // так и не освободился — начинается через waitLimit (2,5 с)
      cue.reportBusy(bear, true);
      start(PlayLook.child);
      final before = cue.serial;
      await tester.pump(const Duration(milliseconds: 1000));
      await tester.pump(const Duration(milliseconds: 1000));
      expect(cue.serial, before);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 16));
      expect(cue.face, BearFace.surprised);
      play.abort();
      tearDownPlay();
    });

    testWidgets('мишка так и не доиграл — следующий шаг через stepLimit', (
      tester,
    ) async {
      setUpPlay(stepLimit: const Duration(seconds: 1));
      start(PlayLook.child);
      expect(cue.face, BearFace.surprised);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(cue.face, BearFace.touch);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(cue.face, BearFace.laugh);
      await tester.pump(const Duration(milliseconds: 1100));
      expect(play.busy, isFalse);
      expect(credits, 1);
      tearDownPlay();
    });
  });

  group('Прыжки игрушки и подскоки мишки', () {
    test('прыжок: присела — в воздухе — приземлилась', () {
      final crouch = PlayDirector.hopPose(0.06, 0.4, 0.1);
      expect(crouch.lift, 0);
      expect(crouch.sy, lessThan(1));
      expect(crouch.sx, greaterThan(1));
      final top = PlayDirector.hopPose(0.5, 0.4, 0.1);
      expect(top.lift, closeTo(0.4, 1e-9));
      expect(top.sy, greaterThan(1));
      expect(top.tilt, closeTo(0.1, 1e-9));
      final land = PlayDirector.hopPose(0.94, 0.4, 0.1);
      expect(land.lift, 0);
      expect(land.sy, lessThan(1));
    });

    testWidgets(
      'нажали — игрушка «зовёт»; в «Смехе» мишка подпрыгивает дважды',
      (tester) async {
        setUpPlay();
        start(PlayLook.child);
        // первый скачок — в середине прыжка игрушка выше всего
        final first = play.toyPoseAt(PlayDirector.hopLength / 2);
        expect(first, isNotNull);
        expect(first!.lift, closeTo(0.42, 1e-6));
        expect(play.bearLiftAt(0.2), 0, reason: 'до «Смеха» мишка не прыгает');
        await tester.pump(const Duration(milliseconds: 500));
        play.bearDone();
        await tester.pump(const Duration(milliseconds: 500));
        play.bearDone(); // «Смех»
        final laughAt = play.time.value;
        final hop = laughAt + PlayDirector.bearHopsAfterLaugh.first + 0.15;
        expect(play.bearLiftAt(hop), closeTo(PlayDirector.bearHopHeight, 1e-6));
        expect(
          play.bearLiftAt(laughAt + 1.5),
          0,
          reason: 'подскоков два, в начале',
        );
        // игрушка скачет в такт «ха»
        expect(play.toyPoseAt(laughAt + 0.75 + 0.18), isNotNull);
        play.abort();
        expect(play.toyPoseAt(0.18), isNull, reason: 'сцены нет — стоит');
        tearDownPlay();
      },
    );

    testWidgets('малыш не подпрыгивает; «уменьшить движение» — только клипы', (
      tester,
    ) async {
      setUpPlay();
      start(PlayLook.baby);
      play.bearDone(); // «Смех»
      final laughAt = play.time.value;
      expect(play.bearLiftAt(laughAt + 0.2), 0);
      expect(play.toyPoseAt(laughAt + 0.93), isNotNull);
      play.abort();

      start(PlayLook.child, reduced: true);
      expect(play.toyPoseAt(0.18), isNull);
      play
        ..bearDone()
        ..bearDone();
      expect(play.bearLiftAt(play.time.value + 0.2), 0);
      play.bearDone();
      expect(credits, 2, reason: 'засчитано и без прыжков');
      tearDownPlay();
    });
  });

  group('Кто играет и с какой игрушкой', () {
    test('новорождённому игры нет; малыш стадии 2; девочка — так же', () {
      expect(playLookOf(hero: BearSkin.boy, server: BearStage.newborn), isNull);
      expect(
        playLookOf(hero: BearSkin.boy, server: BearStage.crawling),
        PlayLook.baby,
      );
      for (final stage in [
        BearStage.firstSteps,
        BearStage.growing,
        BearStage.adult,
      ]) {
        expect(playLookOf(hero: BearSkin.boy, server: stage), PlayLook.child);
      }
      // девочка — как мальчик (12.12: её малышка, «Вариант №1»)
      for (final stage in BearStage.values) {
        expect(
          playLookOf(hero: BearSkin.girl, server: stage),
          playLookOf(hero: BearSkin.boy, server: stage),
          reason: '$stage',
        );
      }
      // проверочная плитка стадии подменяет стадию сервера
      expect(
        playLookOf(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        isNull,
      );
      expect(
        playLookOf(
          hero: BearSkin.boy,
          server: BearStage.newborn,
          picked: BearStage.growing,
        ),
        PlayLook.child,
      );
    });

    test('ближняя игрушка справа, её нет — слева, нет обеих — без игрушки', () {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
        owned: {'cubes', 'bunny'},
        placed: const {},
      );
      game
        ..placeInSlot('nursery.toy_right', 'cubes')
        ..placeInSlot('nursery.toy_left', 'bunny');
      expect(playToySlot(game), 'nursery.toy_right');
      game.clearSlot('nursery.toy_right');
      expect(playToySlot(game), 'nursery.toy_left');
      game.clearSlot('nursery.toy_left');
      expect(playToySlot(game), isNull);
      game.dispose();
      bear.dispose();
    });

    test('у каждой игрушки у ковра — разделённый слой и обе картинки', () {
      final pairs = [
        for (final key in roomRenders.keys)
          if (key.startsWith('nursery.toy_left/') ||
              key.startsWith('nursery.toy_right/'))
            key,
      ];
      expect(pairs, hasLength(12));
      for (final key in pairs) {
        final [slot, item] = key.split('/');
        final toy = playToys[key];
        expect(toy, isNotNull, reason: key);
        expect(toy!.footY, inExclusiveRange(0, 1), reason: key);
        expect(toy.height, inExclusiveRange(0.3, 1), reason: key);
        expect(
          File(playToyAsset(slot, item)).existsSync(),
          isTrue,
          reason: key,
        );
        expect(
          File(playShadowAsset(slot, item)).existsSync(),
          isTrue,
          reason: key,
        );
      }
    });
  });

  testWidgets('игрушка в прыжке — отдельно от тени; вне сцены — прежний слой', (
    tester,
  ) async {
    setUpPlay();
    final bear = BearController();
    final game = GameState(
      bear: bear,
      profile: PetProfile(name: 'Тедди', birthAt: DateTime(2026, 6, 1)),
      owned: {'cubes'},
      placed: const {},
    );
    game.placeInSlot('nursery.toy_right', 'cubes');
    const size = Size(941 * 0.5, 1672 * 0.5);
    await tester.binding.setSurfaceSize(size);
    Widget scene() => MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ru'),
      home: SizedBox.fromSize(
        size: size,
        child: Stack(
          children: [
            for (final depth in SlotDepth.values)
              Positioned.fill(
                child: RoomSlotLayer(
                  game: game,
                  room: RoomKind.nursery,
                  depth: depth,
                  play: play,
                  onTapItem: (_, _) {},
                  onTapEmpty: (_) {},
                ),
              ),
          ],
        ),
      ),
    );
    Finder image(String asset) => find.byWidgetPredicate(
      (w) =>
          w is Image &&
          w.image is AssetImage &&
          (w.image as AssetImage).assetName == asset,
    );
    const layer = 'assets/rooms/nursery/items/toy_right__cubes.webp';
    final toyAsset = playToyAsset('nursery.toy_right', 'cubes');

    await tester.pumpWidget(scene());
    expect(find.byType(PlayToyHop), findsNothing);
    expect(image(layer), findsOneWidget);

    start(PlayLook.child);
    await tester.pumpWidget(scene());
    expect(find.byType(PlayToyHop), findsOneWidget);
    // середина первого скачка: игрушка без тени, тень на полу
    await tester.pump(const Duration(milliseconds: 180));
    expect(image(toyAsset), findsOneWidget);
    expect(
      image(playShadowAsset('nursery.toy_right', 'cubes')),
      findsOneWidget,
    );
    expect(image(layer), findsNothing);
    // между скачками — снова прежний слой
    await tester.pump(const Duration(milliseconds: 600));
    expect(image(layer), findsOneWidget);
    expect(image(toyAsset), findsNothing);

    play.abort();
    await tester.pumpWidget(scene());
    expect(find.byType(PlayToyHop), findsNothing);
    await tester.binding.setSurfaceSize(null);
    game.dispose();
    bear.dispose();
    tearDownPlay();
  });
}
