import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/memory_store.dart';
import 'package:teddy_tales/backend/progress_sync.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/test_stubs.dart';
import 'package:teddy_tales/widgets/emotion_test_strip.dart';
import 'package:teddy_tales/widgets/kitchen_baby.dart';
import 'package:teddy_tales/widgets/kitchen_scene.dart';
import 'package:teddy_tales/widgets/nursery_baby.dart';
import 'package:teddy_tales/widgets/room_scene_backdrop.dart';
import 'package:teddy_tales/game/room_kind.dart';

/// Малыш стадий 1–2 и бутылочка (заказчик 01.12: «сначала показать Ирине
/// вживую… бутылка с малышом тоже нужна»). `docs/baby-stage.md`.
///
/// Нативный Rive в тестах не поднимается: голова малыша не загружается и
/// ничего не доигрывает — «доиграл» здесь говорит тест.
void main() {
  group('Кого показывать', () {
    test('по стадии сервера малыш не включается, пока нет «да»', () {
      expect(kBabyByStage, isFalse);
      for (final stage in BearStage.values) {
        expect(
          babyLook(hero: BearSkin.boy, server: stage),
          BabyLook.child,
          reason: '$stage',
        );
      }
    });

    test('после «да» стадии 1–2 сами показывают малыша', () {
      BabyLook look(BearStage s) =>
          babyLook(hero: BearSkin.boy, server: s, byStage: true);
      expect(look(BearStage.newborn), BabyLook.lying);
      expect(look(BearStage.crawling), BabyLook.sitting);
      expect(look(BearStage.firstSteps), BabyLook.child);
      expect(look(BearStage.growing), BabyLook.child);
      expect(look(BearStage.adult), BabyLook.child);
    });

    test('проверочная плитка подменяет стадию', () {
      expect(
        babyLook(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BabyLook.lying,
      );
      // «Ребёнок» плиткой — даже на стадии 1 с включённым флагом
      expect(
        babyLook(
          hero: BearSkin.boy,
          server: BearStage.newborn,
          picked: BearStage.growing,
          byStage: true,
        ),
        BabyLook.child,
      );
    });

    test('у девочки малыша нет никогда (ждёт её образцов)', () {
      for (final picked in [null, ...BearStage.values]) {
        for (final byStage in [false, true]) {
          expect(
            babyLook(
              hero: BearSkin.girl,
              server: BearStage.newborn,
              picked: picked,
              byStage: byStage,
            ),
            BabyLook.child,
          );
        }
      }
    });

    test('кнопки кухни и ванной — по плитке, у девочки — по серверу', () {
      expect(
        buttonStage(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BearStage.newborn,
      );
      expect(
        buttonStage(hero: BearSkin.boy, server: BearStage.newborn),
        BearStage.newborn,
      );
      expect(
        buttonStage(
          hero: BearSkin.girl,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BearStage.growing,
      );
    });

    test('плитка по кругу: ребёнок → новорождённый → малыш → ребёнок', () {
      expect(nextPickedStage(BabyLook.child), BearStage.newborn);
      expect(nextPickedStage(BabyLook.lying), BearStage.crawling);
      expect(nextPickedStage(BabyLook.sitting), BearStage.growing);
    });
  });

  group('Плитка стадии в ленте эмоций', () {
    Future<BearFaceCue> pump(
      WidgetTester tester, {
      BearSkin skin = BearSkin.boy,
    }) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmotionTestStrip(cue: cue, skin: skin),
            ),
          ),
        ),
      );
      return cue;
    }

    testWidgets('вторая, без номера; номера эмоций прежние', (tester) async {
      await pump(tester);
      final hero = tester.getRect(
        find.byKey(const ValueKey('emotion-test-hero')),
      );
      final stage = tester.getRect(
        find.byKey(const ValueKey('emotion-test-stage')),
      );
      final first = tester.getRect(
        find.byKey(const ValueKey('emotion-test-love')),
      );
      expect(stage.left - hero.right, closeTo(EmotionTestStrip.gap, 0.01));
      expect(first.left - stage.right, closeTo(EmotionTestStrip.gap, 0.01));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('emotion-test-love')),
          matching: find.text('1'),
        ),
        findsOneWidget,
      );
      expect(find.text('Ребёнок'), findsOneWidget);
    });

    testWidgets('тап — следующая стадия по кругу, на сервер не уходит', (
      tester,
    ) async {
      final cue = await pump(tester);
      final tile = find.byKey(const ValueKey('emotion-test-stage'));
      await tester.tap(tile);
      await tester.pump();
      expect(cue.stage.value, BearStage.newborn);
      expect(find.text('Новорождённый'), findsOneWidget);
      await tester.tap(tile);
      await tester.pump();
      expect(cue.stage.value, BearStage.crawling);
      expect(find.text('Малыш'), findsOneWidget);
      await tester.tap(tile);
      await tester.pump();
      expect(cue.stage.value, BearStage.growing);
      expect(find.text('Ребёнок'), findsOneWidget);
      // эмоции и герой не трогаются
      expect(cue.face, isNull);
      expect(cue.hero.value, isNull);
    });

    testWidgets('у девочки — уведомление сверху, стадия не меняется', (
      tester,
    ) async {
      final cue = await pump(tester, skin: BearSkin.girl);
      await tester.tap(find.byKey(const ValueKey('emotion-test-stage')));
      await tester.pumpAndSettle();
      expect(cue.stage.value, isNull);
      expect(find.text(kGirlBabyToast), findsOneWidget);
      final toast = tester.getRect(find.text(kGirlBabyToast));
      expect(toast.top, lessThan(200));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });

  group('Бутылочка на кухне', () {
    late BearFaceCue cue;
    late List<BearFace?> shown;
    late int away;
    late int done;

    setUp(() {
      cue = BearFaceCue();
      shown = [];
      away = 0;
      done = 0;
      cue.addListener(() => shown.add(cue.face));
    });
    tearDown(() => cue.dispose());

    Widget kitchen({int bottle = 0, KitchenMeal? meal, bool newborn = true}) =>
        MaterialApp(
          home: SizedBox(
            width: 400,
            height: 711,
            child: KitchenBaby(
              cue: cue,
              mood: BearMood.normal,
              trait: BearTrait.active,
              newborn: newborn,
              bottle: bottle,
              meal: meal,
              onBottleAway: () => away++,
              onBottleDone: () => done++,
            ),
          ),
        );

    void babyDone(WidgetTester tester) =>
        tester.widget<RiveBearTrial>(find.byType(RiveBearTrial)).onDone!();

    /// Голова рига уже показывала эмоцию (у неё ленивый контроллер позы,
    /// который иначе создаётся при уходе со сцены, — особенность
    /// `RiveBearTrial`, не кухни): как в приложении, где мишка живой.
    Future<void> warm(WidgetTester tester) async {
      cue.show(BearFace.love);
      await tester.pump();
      shown.clear();
    }

    BearMood headMood(WidgetTester tester) =>
        tester.widget<RiveBearTrial>(find.byType(RiveBearTrial)).mood;

    /// Голова не начинает своих движений и не ловит касаний — бутылочка в
    /// лапках.
    bool headHeld(WidgetTester tester) {
      final head = find.byType(RiveBearTrial);
      final still = tester.widget<RiveBearTrial>(head).holdStill;
      final deaf = tester
          .widget<IgnorePointer>(
            find.ancestor(of: head, matching: find.byType(IgnorePointer)).first,
          )
          .ignoring;
      expect(deaf, still);
      return still;
    }

    testWidgets('появилась → у рта пьёт → ушла → довольный', (tester) async {
      await tester.pumpWidget(kitchen());
      await warm(tester);
      expect(
        find.image(const AssetImage(KitchenBaby.bottleAsset)),
        findsNothing,
      );
      // новорождённый: глаза чаще прикрыты
      expect(headMood(tester), BearMood.sleepy);
      expect(headHeld(tester), isFalse);

      await tester.pumpWidget(kitchen(bottle: 1));
      expect(find.image(const AssetImage(KitchenBaby.bottleAsset)), findsOne);
      // бутылочка в лапках: голова своих движений не начинает
      expect(headHeld(tester), isTrue);
      // подход: появилась (0,3 с), взял (0,2 с), поднёс (0,6 с)
      await tester.pump(const Duration(milliseconds: 600));
      // повторное нажатие, пока идёт кормление, ничего не делает
      await tester.pumpWidget(kitchen(bottle: 2));
      await tester.pump(const Duration(milliseconds: 600));
      // пьёт: глаза довольно прикрыты, клипов поверх нет (рот закрыт
      // соской, «Жуёт» открыл бы глаза)
      expect(headMood(tester), BearMood.sleepy);
      expect(shown, isEmpty);
      expect(headHeld(tester), isTrue);
      // «доиграл» во время питья (разбивка покоя) шаг не двигает
      babyDone(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(away, 0);
      await tester.pump(const Duration(milliseconds: 2600));
      expect(away, 1);
      // опускает бутылочку — всё ещё в лапках
      expect(headHeld(tester), isTrue);

      // опустил, лапки ушли, бутылочка растаяла — «Вкусно»
      await tester.pump(const Duration(milliseconds: 800));
      expect(shown, [BearFace.treat]);
      expect(headHeld(tester), isFalse);
      expect(done, 0);
      babyDone(tester);
      await tester.pump();
      expect(done, 1);
      expect(
        find.image(const AssetImage(KitchenBaby.bottleAsset)),
        findsNothing,
      );

      // снова можно
      await tester.pumpWidget(kitchen(bottle: 3));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.image(const AssetImage(KitchenBaby.bottleAsset)), findsOne);
      await tester.pump(const Duration(seconds: 15));
    });

    testWidgets('реакция так и не доиграла — кормление всё равно кончается', (
      tester,
    ) async {
      await tester.pumpWidget(kitchen());
      await warm(tester);
      await tester.pumpWidget(kitchen(bottle: 1));
      await tester.pump(const Duration(milliseconds: 1200));
      await tester.pump(KitchenBaby.drinkTime);
      await tester.pump(const Duration(milliseconds: 100));
      expect(away, 1);
      await tester.pump(const Duration(milliseconds: 800));
      expect(shown, [BearFace.treat]);
      await tester.pump(const Duration(seconds: 9));
      expect(done, 1);
    });

    testWidgets('малыш (стадия 2) ест блюда как «ребёнок»', (tester) async {
      await tester.pumpWidget(kitchen(newborn: false));
      expect(headMood(tester), BearMood.normal);
      await tester.pumpWidget(
        kitchen(
          newborn: false,
          meal: const KitchenMeal(id: 1, mood: KitchenMood.happy),
        ),
      );
      expect(cue.face, BearFace.chew);
      babyDone(tester);
      expect(cue.face, BearFace.treat);
      // бутылочка у малыша стадии 2 не начинается
      await tester.pumpWidget(kitchen(newborn: false, bottle: 1));
      await tester.pump(const Duration(seconds: 2));
      expect(
        find.image(const AssetImage(KitchenBaby.bottleAsset)),
        findsNothing,
      );
      await tester.pump(const Duration(seconds: 20));
    });
  });

  group('Еда от бутылочки', () {
    test('«Еда» растёт локально, на сервер — уход «покормить»', () async {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 12, 1)),
        walletFloor: 0,
      );
      final store = MemoryStore();
      final sync = ProgressSync(store: store, bear: bear, game: game);
      addTearDown(sync.dispose);
      final before = bear.stats.food;
      game.feedWithBottle();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        bear.stats.food,
        closeTo((before + GameState.bottleFood).clamp(0, 100), 0.01),
      );
      expect(store.pending, [BearAction.feed]);
    });

    test('блюда через уход не дублируются', () async {
      final bear = BearController();
      final game = GameState(
        bear: bear,
        profile: PetProfile(name: 'Тишка', birthAt: DateTime.utc(2026, 12, 1)),
        walletFloor: 0,
      );
      final store = MemoryStore();
      final sync = ProgressSync(store: store, bear: bear, game: game);
      addTearDown(sync.dispose);
      bear.feedBear();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(store.pending, isEmpty);
    });
  });

  group('Малыш в игровой — в экране', () {
    for (final size in const [Size(393, 852), Size(820, 1180)]) {
      for (final look in const [BabyLook.lying, BabyLook.sitting]) {
        test('$look на $size', () {
          final tablet = size.width >= 700;
          final frame = RoomFrame.of(size, RoomKind.nursery, tablet: tablet);
          final u = NurseryBaby.unit(frame);
          final o = NurseryBaby.origin(frame, look, size.width);
          final head = NurseryBaby.toScene(
            frame,
            look,
            size.width,
            const Offset(512, 415),
          );
          // голова малыша мельче, чем у «ребёнка»
          expect(u * 1024, lessThan(frame.bearHeight));
          // целиком в ширине экрана (лёжа — от макушки до ножек)
          final left = look == BabyLook.lying ? 100.0 : 241.0;
          final right = look == BabyLook.lying ? 1109.0 : 811.0;
          expect(o.dx + left * u, greaterThanOrEqualTo(0));
          expect(o.dx + right * u, lessThanOrEqualTo(size.width));
          // голова над полом, ниже шапки
          expect(head.dy, lessThan(frame.standY));
          expect(head.dy, greaterThan(size.height * 0.3));
        });
      }
    }
  });
}
