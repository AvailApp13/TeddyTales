// Грузит настоящий риг мишки (rive_native) — метка «rive», см. dart_test.yaml.
@Tags(['rive'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teddy_tales/backend/memory_store.dart';
import 'package:teddy_tales/backend/progress_sync.dart';
import 'package:teddy_tales/bear/baby_idle.dart';
import 'package:teddy_tales/bear/bear_action.dart';
import 'package:teddy_tales/bear/bear_controller.dart';
import 'package:teddy_tales/bear/bear_life.dart';
import 'package:teddy_tales/bear/bear_rig_spec.dart';
import 'package:teddy_tales/bear/bear_state.dart';
import 'package:teddy_tales/bear/bear_stats.dart';
import 'package:teddy_tales/bear/rive_bear_trial.dart';
import 'package:teddy_tales/game/baby_look.dart';
import 'package:teddy_tales/game/game_state.dart';
import 'package:teddy_tales/game/pet_profile.dart';
import 'package:teddy_tales/game/test_stubs.dart';
import 'package:teddy_tales/l10n/l10n.dart';
import 'package:teddy_tales/widgets/baby_body.dart';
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
    // Заказчик 05.12: «важно поставить стадии рождения» — малыш по стадии
    // сервера включён (`kBabyByStage`), без плитки.
    test('по стадии сервера включено: мальчик 1–2 — малыш, 3+ — ребёнок', () {
      expect(kBabyByStage, isTrue);
      BabyLook boy(BearStage s) => babyLook(hero: BearSkin.boy, server: s);
      expect(boy(BearStage.newborn), BabyLook.newborn);
      expect(boy(BearStage.crawling), BabyLook.sitting);
      expect(boy(BearStage.firstSteps), BabyLook.child);
      expect(boy(BearStage.growing), BabyLook.child);
      expect(boy(BearStage.adult), BabyLook.child);
    });

    test('девочка на стадиях 1–2 — «ребёнок», и кнопки у неё «ребёнка»', () {
      // Заказчик 06.12 (U-02): пока у девочки нет своего малыша, на стадиях
      // 1–2 у неё кнопки «ребёнка» — блюда, готовка, обычное купание, — а
      // не «Бутылочка» и «Подгузник» с «скоро: ждём анимацию малыша».
      for (final stage in BearStage.values) {
        expect(
          babyLook(hero: BearSkin.girl, server: stage),
          BabyLook.child,
          reason: '$stage',
        );
        final buttons = buttonStage(hero: BearSkin.girl, server: stage);
        expect(buttons, isNot(BearStage.newborn), reason: '$stage');
        expect(
          buttons,
          stage.riveValue < kGirlButtonStage.riveValue
              ? kGirlButtonStage
              : stage,
          reason: '$stage',
        );
        // плитка «Новорождённый» у девочки ничего не меняет
        expect(
          buttonStage(
            hero: BearSkin.girl,
            server: stage,
            picked: BearStage.newborn,
          ),
          buttons,
          reason: '$stage',
        );
      }
    });

    test('ванная: у новорождённого только «Подгузник», «В туалет» нет', () {
      // Заказчик 06.12: U-48 — «Искупаться» у новорождённого спрятана;
      // U-26 — «В туалет» спрятана у всех (туалета в ТЗ нет).
      expect(bathButtons(BearStage.newborn), [BathButton.diaper]);
      for (final stage in BearStage.values.skip(1)) {
        expect(bathButtons(stage), [BathButton.wash], reason: '$stage');
      }
      List<BathButton> of(BearSkin hero, BearStage server) =>
          bathButtons(buttonStage(hero: hero, server: server));
      expect(of(BearSkin.boy, BearStage.newborn), [BathButton.diaper]);
      expect(of(BearSkin.boy, BearStage.crawling), [BathButton.wash]);
      // девочка на стадии 1 купается «ребёнком» (U-02)
      expect(of(BearSkin.girl, BearStage.newborn), [BathButton.wash]);
      expect(of(BearSkin.girl, BearStage.crawling), [BathButton.wash]);
    });

    test('кнопки мальчика без плитки — по стадии сервера', () {
      for (final stage in BearStage.values) {
        expect(buttonStage(hero: BearSkin.boy, server: stage), stage);
      }
    });

    test('если флаг снова выключить — по стадии сервера «ребёнок»', () {
      for (final stage in BearStage.values) {
        expect(
          babyLook(hero: BearSkin.boy, server: stage, byStage: false),
          BabyLook.child,
          reason: '$stage',
        );
      }
      // плитка работает и с выключенным флагом
      expect(
        babyLook(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.crawling,
          byStage: false,
        ),
        BabyLook.sitting,
      );
    });

    test('у мальчика бутылочка и подгузник видны только малышу', () {
      // Подсказки «Бутылочка — у малыша…» / «Подгузник — у малыша…»
      // (`kBottleHintToast`, `kDiaperHintToast`) выходят, когда кнопка
      // новорождённого есть, а на экране не новорождённый. С включённым
      // флагом такого сочетания у мальчика нет — ни по серверу, ни с
      // плиткой: настоящий игрок проверочного текста не увидит.
      for (final server in BearStage.values) {
        for (final picked in [null, ...BearStage.values]) {
          final newborn =
              buttonStage(hero: BearSkin.boy, server: server, picked: picked) ==
              BearStage.newborn;
          if (!newborn) continue;
          expect(
            babyLook(hero: BearSkin.boy, server: server, picked: picked),
            BabyLook.newborn,
            reason: 'сервер $server, плитка $picked',
          );
        }
      }
    });

    test('проверочная плитка подменяет стадию', () {
      expect(
        babyLook(
          hero: BearSkin.boy,
          server: BearStage.growing,
          picked: BearStage.newborn,
        ),
        BabyLook.newborn,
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

    test('«Искупаться»: малыш стадии 2 купается, новорождённый — нет', () {
      WashReply boy(BearStage server, [BearStage? picked]) =>
          washReply(hero: BearSkin.boy, server: server, picked: picked);
      WashReply girl(BearStage server) =>
          washReply(hero: BearSkin.girl, server: server);
      // настоящий аккаунт мальчика: новорождённого не купают — «искупаем,
      // когда подрастёт» на его языке; малыш стадии 2 купается своей сценой
      // (заказчик 12.12: «Да, делай купание малыша»)
      expect(boy(BearStage.newborn), WashReply.notYet);
      expect(boy(BearStage.crawling), WashReply.bath);
      expect(boy(BearStage.firstSteps), WashReply.bath);
      expect(boy(BearStage.growing), WashReply.bath);
      expect(boy(BearStage.adult), WashReply.bath);
      // плитка «Малыш» — купается малышом (до 12.12 — проверочное «скоро»);
      // «Новорождённый» — как у новорождённого; «Ребёнок» — купается и на
      // стадии 2
      expect(boy(BearStage.growing, BearStage.crawling), WashReply.bath);
      expect(boy(BearStage.crawling, BearStage.crawling), WashReply.bath);
      expect(boy(BearStage.growing, BearStage.newborn), WashReply.notYet);
      expect(boy(BearStage.crawling, BearStage.growing), WashReply.bath);
      // девочка: вид всегда «ребёнок» — купается «ребёнком» и на стадии 1
      // (заказчик 06.12, U-02)
      expect(girl(BearStage.newborn), WashReply.bath);
      expect(girl(BearStage.crawling), WashReply.bath);
      expect(girl(BearStage.growing), WashReply.bath);
      // флаг выключен — малыш стадии 2 по серверу купается «ребёнком»
      expect(
        washReply(
          hero: BearSkin.boy,
          server: BearStage.crawling,
          byStage: false,
        ),
        WashReply.bath,
      );
    });

    test('плитка по кругу — все пять стадий мальчика (08.12)', () {
      expect(nextPickedStage(BearStage.newborn), BearStage.crawling);
      expect(nextPickedStage(BearStage.crawling), BearStage.firstSteps);
      expect(nextPickedStage(BearStage.firstSteps), BearStage.growing);
      expect(nextPickedStage(BearStage.growing), BearStage.adult);
      expect(nextPickedStage(BearStage.adult), BearStage.newborn);
    });

    test('плитка показывает стадию: выбранную, иначе сервера', () {
      for (final s in BearStage.values) {
        expect(tileStage(server: s), s);
        expect(tileStage(server: BearStage.adult, picked: s), s);
      }
      // малыш по стадии выключен — «ребёнок» стадий 1–2 как «Первые шаги»
      expect(
        tileStage(server: BearStage.newborn, byStage: false),
        BearStage.firstSteps,
      );
    });

    test('подписи плитки — на трёх языках (08.12)', () {
      List<String> titles(String lang) {
        final l = lookupAppLocalizations(Locale(lang));
        return [for (final s in BearStage.values) stageTileTitle(l, s)];
      }

      List<String> hints(String lang) {
        final l = lookupAppLocalizations(Locale(lang));
        return [for (final s in BearStage.values) stageTileNext(l, s)];
      }

      expect(titles('ru'), [
        'Новорождённый',
        'Малыш',
        'Первые шаги',
        'Подрастающий',
        'Взрослый',
      ]);
      expect(titles('en'), [
        'Newborn',
        'Baby',
        'First steps',
        'Growing up',
        'Grown-up',
      ]);
      expect(titles('zh'), ['新生', '宝宝', '蹒跚学步', '成长期', '成年']);
      expect(hints('ru'), [
        'показать\nноворождённого',
        'показать\nмалыша',
        'показать\nпервые шаги',
        'показать\nподрастающего',
        'показать\nвзрослого',
      ]);
      // ни одна подпись не пустая и не совпадает с русской
      for (final lang in ['en', 'zh']) {
        for (final (i, h) in hints(lang).indexed) {
          expect(h, isNotEmpty);
          expect(h, isNot(hints('ru')[i]));
        }
      }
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
      // сервер по умолчанию — «Подрастающий»
      expect(find.text('Подрастающий'), findsOneWidget);
    });

    testWidgets('тап — следующая стадия по кругу, на сервер не уходит', (
      tester,
    ) async {
      final cue = await pump(tester);
      final tile = find.byKey(const ValueKey('emotion-test-stage'));
      expect(find.text('показать\nвзрослого'), findsOneWidget);
      for (final (stage, title, next) in [
        (BearStage.adult, 'Взрослый', 'новорождённого'),
        (BearStage.newborn, 'Новорождённый', 'малыша'),
        (BearStage.crawling, 'Малыш', 'первые шаги'),
        (BearStage.firstSteps, 'Первые шаги', 'подрастающего'),
        (BearStage.growing, 'Подрастающий', 'взрослого'),
      ]) {
        await tester.tap(tile);
        await tester.pump();
        expect(cue.stage.value, stage);
        expect(find.text(title), findsOneWidget);
        expect(find.text('показать\n$next'), findsOneWidget);
      }
      // эмоции и герой не трогаются
      expect(cue.face, isNull);
      expect(cue.hero.value, isNull);
    });

    testWidgets('у «Новорождённого» ужат только заголовок, подпись — нет', (
      tester,
    ) async {
      await pump(tester);
      // «Подрастающий» → «Взрослый» → «Новорождённый»
      await tester.tap(find.byKey(const ValueKey('emotion-test-stage')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('emotion-test-stage')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Новорождённый'), findsOneWidget);
      // (шрифт тестов шире настоящего — проверяем устройство, не пиксели)
      Finder boxes(String text) => find.descendant(
        of: find.byKey(const ValueKey('emotion-test-stage')),
        matching: find.ancestor(
          of: find.text(text),
          matching: find.byType(FittedBox),
        ),
      );
      // заголовок и подпись ужимаются каждый сам (свой FittedBox внутри
      // общего) — длинный заголовок не уменьшает подпись
      expect(boxes('Новорождённый'), findsNWidgets(2));
      expect(boxes('показать\nмалыша'), findsNWidgets(2));
      // ближайший FittedBox заголовка подпись не содержит
      final own = find
          .ancestor(
            of: find.text('Новорождённый'),
            matching: find.byType(FittedBox),
          )
          .first;
      expect(
        find.descendant(of: own, matching: find.text('показать\nмалыша')),
        findsNothing,
      );
      // заголовок — в пределах плитки
      final tile = tester.getRect(
        find.byKey(const ValueKey('emotion-test-stage')),
      );
      final title = tester.getRect(find.text('Новорождённый'));
      expect(title.left, greaterThanOrEqualTo(tile.left + 4));
      expect(title.right, lessThanOrEqualTo(tile.right - 4));
    });

    testWidgets('у девочки — уведомление сверху, стадия не меняется', (
      tester,
    ) async {
      final cue = await pump(tester, skin: BearSkin.girl);
      await tester.tap(find.byKey(const ValueKey('emotion-test-stage')));
      await tester.pumpAndSettle();
      expect(cue.stage.value, isNull);
      // у девочки — прежняя подпись
      expect(find.text('Ребёнок'), findsOneWidget);
      expect(find.text('малыш —\nпозже'), findsOneWidget);
      expect(find.text(kGirlBabyToast), findsOneWidget);
      final toast = tester.getRect(find.text(kGirlBabyToast));
      expect(toast.top, lessThan(200));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('плитка стадии — на языке приложения (zh, en)', (tester) async {
    for (final (lang, title, hint) in [
      ('zh', '成长期', '显示\n成年'),
      ('en', 'Growing up', 'show\ngrown-up'),
    ]) {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      await tester.pumpWidget(
        MaterialApp(
          locale: Locale(lang),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: EmotionTestStrip(cue: cue),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final tile = find.byKey(const ValueKey('emotion-test-stage'));
      expect(
        find.descendant(of: tile, matching: find.text(title)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: tile, matching: find.text(hint)),
        findsOneWidget,
      );
    }
  });

  group('Бутылочка на кухне', () {
    late BearFaceCue cue;
    late List<BearFace?> shown;
    late int away;
    late int done;
    late int ate;

    setUp(() {
      cue = BearFaceCue();
      shown = [];
      away = 0;
      done = 0;
      ate = 0;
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
              onAte: () => ate++,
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

    BabyIdle? headBaby(WidgetTester tester) =>
        tester.widget<RiveBearTrial>(find.byType(RiveBearTrial)).baby;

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
      // новорождённый: свой покой — дремлет (глаза чаще прикрыты) при
      // настоящем настроении, за столом дышит 6 с
      expect(headMood(tester), BearMood.normal);
      expect(headBaby(tester), BabyIdle.newbornTable);
      expect(headBaby(tester)!.loopFor('mood_normal'), 'mood_sleepy');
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

    testWidgets('малыш ушёл со сцены посреди кормления — кнопка отпущена', (
      tester,
    ) async {
      await tester.pumpWidget(kitchen());
      await warm(tester);
      await tester.pumpWidget(kitchen(bottle: 1));
      await tester.pump(const Duration(milliseconds: 600));
      expect(done, 0);
      // сменилась комната или вид — малыша на сцене больше нет
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      expect(done, 1);
      // не допил — «Еда» не засчитана
      expect(away, 0);
    });

    testWidgets('глоток: бутылочка качается, соска остаётся у рта', (
      tester,
    ) async {
      await tester.pumpWidget(kitchen());
      await warm(tester);
      await tester.pumpWidget(kitchen(bottle: 1));
      await tester.pump(KitchenBaby.bottleIn);
      await tester.pump(const Duration(milliseconds: 20));
      final bottle = find.image(const AssetImage(KitchenBaby.bottleAsset));
      // середины кадров бутылочки за секунду питья
      final seen = <Offset>[];
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 33));
        seen.add(tester.getCenter(bottle));
      }
      final xs = seen.map((p) => p.dx);
      final ys = seen.map((p) => p.dy);
      double span(Iterable<double> v) =>
          v.reduce((a, b) => a > b ? a : b) - v.reduce((a, b) => a < b ? a : b);
      // донышко ходит на десяток единиц артборда — середина картинки
      // смещается на несколько единиц
      final w = tester.getSize(find.byType(KitchenBaby)).width;
      final u = w * KitchenBaby.side / 1024;
      expect(span(xs) + span(ys), greaterThan(4 * u));
      await tester.pump(const Duration(seconds: 20));
    });

    testWidgets('соска идёт за ртом: голова оглянулась — бутылочка с ней', (
      tester,
    ) async {
      await tester.pumpWidget(kitchen());
      await warm(tester);
      await tester.pumpWidget(kitchen(bottle: 1));
      await tester.pump(KitchenBaby.bottleIn);
      await tester.pump(const Duration(milliseconds: 20));
      // пьёт; глоток замирает на миг в начале питья — берём два кадра подряд
      final bottle = find.image(const AssetImage(KitchenBaby.bottleAsset));
      final before = tester.getCenter(bottle);
      // риг пишет, где сейчас рот: оглянулся — рот на 25 ед. правее
      final spot = tester
          .widget<RiveBearTrial>(find.byType(RiveBearTrial))
          .mouthSpot!;
      spot.value = RiveBearTrial.mouthRest + const Offset(25, 0);
      await tester.pump();
      final after = tester.getCenter(bottle);
      // единица артборда головы в кадре кухни шириной w — w · 512 / 941 / 1024
      final w = tester.getSize(find.byType(KitchenBaby)).width;
      final u = w * KitchenBaby.side / 1024;
      expect(after.dx - before.dx, closeTo(25 * u, 0.1));
      expect(after.dy - before.dy, closeTo(0, 0.1));
      await tester.pump(const Duration(seconds: 20));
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
      // доел — когда дожевал: стол подаёт следующее блюдо (U-55)
      await tester.pump(const Duration(milliseconds: 4000));
      expect(ate, 0);
      await tester.pump(const Duration(milliseconds: 150));
      expect(ate, 1);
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

  // Малыш пьёт из бутылочки: соска у рта, голову ведёт кухня. «Полегчало»
  // от выросшей «Еды» или зевок от ответа сервера посреди кормления увели
  // бы рот от соски — на время кормления экран глушит реакции «живого
  // мишки» (`BearLife.muted`, как у купания).
  group('Кормление не перебивается реакциями на события', () {
    late BearController controller;
    late BearFaceCue cue;
    late BearLife life;
    late List<BearFace?> heard;

    // голоден (еда 20), на кухне
    void enter() {
      controller = BearController(
        initialState: const BearState(
          stats: BearCareStats(
            food: 20,
            hygiene: 60,
            sleep: 60,
            play: 60,
            love: 60,
          ),
        ),
      );
      cue = BearFaceCue();
      life = BearLife(controller: controller, cue: cue);
      heard = [];
      cue.addListener(() => heard.add(cue.face));
      addTearDown(() {
        life.dispose();
        cue.dispose();
        controller.dispose();
      });
    }

    testWidgets('пока пьёт — молчат, допил и доиграл — снова играются', (
      tester,
    ) async {
      enter();
      life
        ..present = true
        ..inKitchen = true;
      await tester.pump();
      heard.clear();
      life.muted = true;
      // допил — «Еда» выросла выше порога отпускания (38): «полегчало»
      controller.feedBear(amount: 35);
      expect(heard, isEmpty, reason: 'голова занята бутылочкой');
      // ответ сервера посреди кормления перевёл «Сон» через порог
      controller.setStats(controller.state.stats.copyWith(sleep: 20));
      expect(heard, isEmpty, reason: 'зевок посреди кормления не нужен');

      // кормление кончилось — события снова играются
      life.muted = false;
      controller.setStats(controller.state.stats.copyWith(hygiene: 20));
      expect(heard, [BearFace.bonusShake]);
    });

    testWidgets('без бутылочки «полегчало» играется, как раньше', (
      tester,
    ) async {
      enter();
      life
        ..present = true
        ..inKitchen = true;
      await tester.pump();
      heard.clear();
      controller.feedBear(amount: 35);
      expect(heard, [BearFace.love]);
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

    test('плитка на аккаунте другой стадии — только на телефоне', () async {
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
      game.feedWithBottle(toServer: false);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(
        bear.stats.food,
        closeTo((before + GameState.bottleFood).clamp(0, 100), 0.01),
      );
      expect(store.pending, isEmpty, reason: 'на сервер не уходит');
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
      test('сидит на месте «ребёнка», целиком в экране — $size', () {
        final tablet = size.width >= 700;
        final frame = RoomFrame.of(size, RoomKind.nursery, tablet: tablet);
        final u = NurseryBaby.unit(frame);
        final o = NurseryBaby.origin(frame);
        final head = NurseryBaby.toScene(frame, const Offset(512, 415));
        // голова малыша мельче, чем у «ребёнка»
        expect(u * 1024, lessThan(frame.bearHeight));
        // целиком в ширине экрана — от лапки до лапки
        expect(o.dx + 241 * u, greaterThanOrEqualTo(0));
        expect(o.dx + 811 * u, lessThanOrEqualTo(size.width));
        // голова над полом, ниже шапки, на вертикали «ребёнка»
        expect(head.dy, lessThan(frame.standY));
        expect(head.dy, greaterThan(size.height * 0.3));
        expect(
          o.dx + BabyBody.sitCenterX * u,
          closeTo(frame.bearCenterX, 1e-9),
        );
      });

      test('сидит на линии стоп «ребёнка», не ниже — $size', () {
        final tablet = size.width >= 700;
        final frame = RoomFrame.of(size, RoomKind.nursery, tablet: tablet);
        final u = NurseryBaby.unit(frame);
        final o = NurseryBaby.origin(frame);
        // стопы «ребёнка»: y 978 его артборда высотой во весь рост
        final childFeet =
            frame.bearTop + BabyBody.childFeet * frame.bearHeight / 1024;
        expect(o.dy + BabyBody.sitFeet * u, closeTo(childFeet, 0.01));
        // под подпись ленты эмоций (она ниже стоп «ребёнка») не уходит
        expect(o.dy + BabyBody.sitFeet * u, lessThan(frame.standY - 10));
      });

      test('хвостик облачка — к левому боку капюшона — $size', () {
        final tablet = size.width >= 700;
        final frame = RoomFrame.of(size, RoomKind.nursery, tablet: tablet);
        expect(
          NurseryBaby.tailPoint(frame),
          NurseryBaby.toScene(frame, const Offset(312, 246)),
        );
      });
    }
  });

  // Заказчик 06.12 (окончательно): мишка не лежит на полу нигде — в
  // игровой и ванной новорождённый сидит анфас, как малыш стадии 2, из
  // готового (лист D, 01). Кухня и спальня — как были.
  group('Новорождённый сидит, как малыш', () {
    test('лежачей позы в приложении нет — только сидящий', () {
      expect(BabyBody.assets, [BabyBody.sitAsset, BabyBody.sitShadowAsset]);
      expect(BabyBody.assets.any((a) => a.contains('lie')), isFalse);
    });

    Future<BearFaceCue> pump(
      WidgetTester tester,
      BabyLook look, {
      BearMood mood = BearMood.normal,
    }) async {
      final cue = BearFaceCue();
      addTearDown(cue.dispose);
      const size = Size(393, 852);
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              Positioned.fill(
                child: NurseryBaby(
                  key: const ValueKey('baby'),
                  look: look,
                  frame: RoomFrame.of(size, RoomKind.nursery),
                  cue: cue,
                  mood: mood,
                  trait: BearTrait.active,
                ),
              ),
            ],
          ),
        ),
      );
      return cue;
    }

    List<String> images(WidgetTester tester) => [
      for (final image in tester.widgetList<Image>(find.byType(Image)))
        (image.image as AssetImage).assetName,
    ];

    for (final look in const [BabyLook.newborn, BabyLook.sitting]) {
      testWidgets('$look: тело и тень — сидящего, голова без поворота', (
        tester,
      ) async {
        await pump(tester, look);
        expect(
          images(tester),
          unorderedEquals([BabyBody.sitShadowAsset, BabyBody.sitAsset]),
        );
        // голова стоит прямо, анфас — как у малыша стадии 2
        expect(
          find.ancestor(
            of: find.byType(RiveBearTrial),
            matching: find.byWidgetPredicate(
              (w) => w is Transform && w.transform.entry(0, 1) != 0,
            ),
          ),
          findsNothing,
        );
        final head = tester.getRect(find.byType(RiveBearTrial));
        final frame = RoomFrame.of(const Size(393, 852), RoomKind.nursery);
        final o = NurseryBaby.origin(frame);
        final u = NurseryBaby.unit(frame);
        expect(head.topLeft, o);
        expect(head.width, closeTo(1024 * u, 1e-9));
        final rig = tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));
        expect(rig.headOnly, isTrue);
      });
    }

    testWidgets('свой покой по возрасту: новорождённый дремлет, малыш '
        'бодрствует (КП 4.2, заказчик 12.12)', (tester) async {
      RiveBearTrial head() =>
          tester.widget<RiveBearTrial>(find.byType(RiveBearTrial));
      // голова получает настоящее настроение, а что показать — решает
      // BabyIdle: новорождённый в обычном и радостном — сонная петля
      await pump(tester, BabyLook.newborn);
      expect(head().mood, BearMood.normal);
      expect(head().baby, BabyIdle.newbornRoom);
      expect(head().baby!.loopFor('mood_normal'), 'mood_sleepy');
      await pump(tester, BabyLook.newborn, mood: BearMood.happy);
      expect(head().mood, BearMood.happy);
      expect(head().baby!.smile('mood_happy'), 0.5);
      // грусть и голод — свои петли
      await pump(tester, BabyLook.newborn, mood: BearMood.sad);
      expect(head().mood, BearMood.sad);
      // малыш стадии 2 — бодрый, дышит 4,5 с
      await pump(tester, BabyLook.sitting);
      expect(head().mood, BearMood.normal);
      expect(head().baby, BabyIdle.sittingRoom);
      expect(6 / head().baby!.idleSpeed('mood_normal'), closeTo(4.5, 1e-9));
    });

    testWidgets('новорождённый → малыш: тот же экземпляр, меняется только '
        'настроение', (tester) async {
      await pump(tester, BabyLook.newborn);
      final before = tester.state(find.byType(NurseryBaby));
      final rig = tester.state(find.byType(RiveBearTrial));
      await pump(tester, BabyLook.sitting);
      expect(tester.state(find.byType(NurseryBaby)), same(before));
      expect(tester.state(find.byType(RiveBearTrial)), same(rig));
    });
  });
}
